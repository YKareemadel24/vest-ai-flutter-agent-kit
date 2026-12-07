import {
  PhotonImage,
  resize,
  SamplingFilter,
} from "npm:@cf-wasm/photon@0.4.0/node";
import {
  maxImageBytes,
  normalizeAttributes,
  ProcessingError,
  providerAdapters,
  type Providers,
} from "./providers.ts";

const signature = [137, 80, 78, 71, 13, 10, 26, 10];
const imageChunks = new Set(["IHDR", "PLTE", "tRNS", "IDAT", "IEND"]);
const maxSide = 1000;
// A provider response only counts as a cutout when it actually removed
// background. The on-device cutout already requires 10% cleared pixels, and a
// usable cutout leaves most of the outer ring transparent. Without these, a
// barely-touched image is published as review_required and previewed as a
// cutout even though it is still the original photo.
const minRemovedFraction = 0.1;
const minBorderTransparentFraction = 0.75;

function decodePhoto(bytes: Uint8Array): PhotonImage {
  if (bytes.length > maxImageBytes) throw new ProcessingError("file_too_large");
  if (!signature.every((byte, index) => bytes[index] === byte)) {
    throw new ProcessingError("unsupported_media_type");
  }
  const invalid = () => new ProcessingError("invalid_image");
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  // Only single-frame pixel chunks enter the codec. Embedded text, EXIF, and compressed profiles are unnecessary.
  const clean = new Uint8Array(bytes.length);
  clean.set(signature);
  let length = signature.length;
  let ended = false;
  let count = 0;
  for (let at = signature.length; at < bytes.length;) {
    if (++count > 2048 || at + 12 > bytes.length) throw invalid();
    const size = view.getUint32(at);
    const end = at + size + 12;
    if (end > bytes.length) throw invalid();
    const type = String.fromCharCode(...bytes.subarray(at + 4, at + 8));
    if (count === 1) {
      if (type !== "IHDR" || size !== 13) throw invalid();
      const width = view.getUint32(at + 8), height = view.getUint32(at + 12);
      if (!width || !height) throw invalid();
      if (width > maxSide || height > maxSide) {
        throw new ProcessingError("file_too_large");
      }
    } else if (type === "IHDR") throw invalid();
    if (type === "IEND") {
      if (size !== 0 || end !== bytes.length) throw invalid();
      ended = true;
    }
    if (imageChunks.has(type)) {
      clean.set(bytes.subarray(at, end), length);
      length += end - at;
    } else if (
      type === "acTL" || type === "fcTL" || type === "fdAT" ||
      /^[A-Z]/.test(type)
    ) {
      throw invalid();
    }
    at = end;
  }
  if (!ended) throw invalid();
  try {
    return PhotonImage.new_from_byteslice(clean.subarray(0, length));
  } catch {
    throw invalid();
  }
}

function normalizedPhoto(input: Uint8Array) {
  const image = decodePhoto(input);
  try {
    return image.get_bytes();
  } finally {
    image.free();
  }
}

function artifacts(bytes: Uint8Array) {
  const decoded = decodePhoto(bytes);
  const width = decoded.get_width(), height = decoded.get_height();
  let pixels: Uint8Array;
  try {
    pixels = decoded.get_raw_pixels();
  } finally {
    decoded.free();
  }
  const total = width * height;
  let visible = 0, transparent = 0, border = 0, borderTransparent = 0;
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const at = (y * width + x) * 4 + 3;
      const alpha = pixels[at];
      if (alpha >= 128) visible++;
      if (alpha <= 16) transparent++;
      if (x === 0 || y === 0 || x === width - 1 || y === height - 1) {
        border++;
        if (alpha <= 16) borderTransparent++;
      }
      // Some matte providers leave the original background's RGB values under fully transparent pixels.
      if (alpha === 0) pixels[at - 3] = pixels[at - 2] = pixels[at - 1] = 0;
    }
  }
  const removed = transparent / total;
  const borderRemoved = borderTransparent / border;
  const minPixels = Math.max(1, Math.ceil(total / 1000));
  if (
    Math.min(visible, transparent) < minPixels ||
    removed < minRemovedFraction ||
    borderRemoved < minBorderTransparentFraction
  ) {
    // Fractions only: hosted logs must never receive image data.
    console.warn(
      `Cutout rejected: removed=${removed.toFixed(3)} border=${borderRemoved.toFixed(3)}`,
    );
    throw new ProcessingError("provider_unavailable");
  }
  const image = new PhotonImage(pixels, width, height);
  try {
    const cutout = image.get_bytes();
    const scale = 256 / Math.max(width, height);
    if (scale >= 1) return { cutout, thumbnail: cutout };
    const small = resize(
      image,
      Math.max(1, Math.round(width * scale)),
      Math.max(1, Math.round(height * scale)),
      SamplingFilter.Triangle,
    );
    try {
      return { cutout, thumbnail: small.get_bytes() };
    } finally {
      small.free();
    }
  } finally {
    image.free();
  }
}

export async function processPhoto(
  input: Uint8Array,
  providers: Providers = providerAdapters(),
): Promise<{
  cutout: Uint8Array;
  thumbnail: Uint8Array;
  attributes: Record<string, unknown>;
}> {
  const photo = normalizedPhoto(input);
  let media;
  try {
    media = artifacts(await providers.remove(photo));
  } catch (error) {
    if (error instanceof ProcessingError && error.code === "provider_timeout") {
      throw error;
    }
    throw new ProcessingError("provider_unavailable");
  }
  let attributes = {};
  if (providers.classify) {
    try {
      attributes = normalizeAttributes(
        await providers.classify(media.thumbnail),
      );
    } catch {
      // Review still works when labeling is unavailable.
    }
  }
  return { ...media, attributes };
}
