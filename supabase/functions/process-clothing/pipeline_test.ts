import assert from "node:assert/strict";
import { PhotonImage } from "npm:@cf-wasm/photon@0.4.0/node";
import { processPhoto } from "./pipeline.ts";
import { providerAdapters, type Send } from "./providers.ts";

function png(
  width: number,
  height: number,
  alpha: "cutout" | "opaque" | "blank" | "corner",
) {
  const pixels = new Uint8Array(width * height * 4);
  for (let i = 0; i < width * height; i++) {
    const x = i % width, y = Math.floor(i / width);
    const opaque = alpha === "opaque" ||
      (alpha === "cutout" &&
        x >= width / 4 && x < width * 3 / 4 &&
        y >= height / 4 && y < height * 3 / 4) ||
      (alpha === "corner" && !(x < 32 && y < 32));
    pixels.set([180, 24, 65, opaque ? 255 : 0], i * 4);
  }
  const image = new PhotonImage(pixels, width, height);
  try {
    return image.get_bytes();
  } finally {
    image.free();
  }
}

const original = png(512, 256, "opaque");
const cutout = png(512, 256, "cutout");
const remove = () => Promise.resolve(cutout);

Deno.test("produces decodable PNGs, preserves transparency and normalizes only supported suggestions", async () => {
  const result = await processPhoto(original, {
    remove,
    classify: () =>
      Promise.resolve({
        name: " Red tee ",
        category: "top",
        subcategory: "T-shirt",
        primary_color_hex: "#ad184f",
        style_tags: ["casual", "CASUAL", "unlisted"],
        coverage_tags: ["short_sleeve"],
        season_tags: ["summer"],
        gender: "unrequested",
        confidence: 0.9,
      }),
  });
  assert.deepEqual(result.attributes, {
    name: "Red tee",
    category: "Tops",
    subcategory: "t-shirt",
    primary_color_hex: "#AD184F",
    style_tags: ["casual"],
    coverage_tags: ["short_sleeve"],
    season_tags: ["summer"],
  });
  for (
    const [bytes, width] of [[result.cutout, 512], [
      result.thumbnail,
      256,
    ]] as const
  ) {
    const image = PhotonImage.new_from_byteslice(bytes);
    try {
      assert.equal(image.get_width(), width);
      assert.equal(image.get_height(), width / 2);
      const pixels = image.get_raw_pixels();
      assert.deepEqual([...pixels.slice(0, 4)], [0, 0, 0, 0]);
      const center = ((image.get_height() >> 1) * width + (width >> 1)) * 4;
      assert.deepEqual(
        [...pixels.slice(center, center + 4)],
        [180, 24, 65, 255],
      );
    } finally {
      image.free();
    }
  }
});

Deno.test("a tagger outage or invalid guesses leaves a usable cutout and unknown labels", async () => {
  for (
    const classify of [
      () => Promise.reject(new Error("provider failure")),
      () =>
        Promise.resolve({
          category: "plant",
          name: "unknown",
          primary_color_hex: "red",
          season_tags: ["all"],
          gender: "male",
        }),
    ]
  ) {
    const result = await processPhoto(original, { remove, classify });
    assert.deepEqual(result.attributes, {});
    assert.ok(result.thumbnail.length);
  }
});

Deno.test("rejects malformed, oversized and truncated inputs before sending a photo", async () => {
  const oversized = original.slice();
  new DataView(oversized.buffer).setUint32(16, 1001);
  // Valid PNG chunk checksums around an invalid compressed pixel stream.
  const corrupt = new Uint8Array(33 + 15 + 12);
  corrupt.set(original.subarray(0, 33));
  const view = new DataView(corrupt.buffer);
  view.setUint32(33, 3);
  corrupt.set(new TextEncoder().encode("IDATxxx"), 37);
  view.setUint32(44, 0x1a107dba);
  corrupt.set(original.subarray(-12), 48);
  const samples = [
    [new Uint8Array(12), "unsupported_media_type"],
    [oversized, "file_too_large"],
    [corrupt, "invalid_image"],
    [original.slice(0, -12), "invalid_image"],
    [new Uint8Array(5 * 1024 * 1024 + 1), "file_too_large"],
  ] as const;
  let sent = 0;
  for (const [sample, code] of samples) {
    await assert.rejects(
      processPhoto(sample, {
        remove: () => {
          sent++;
          return remove();
        },
      }),
      { code },
    );
  }
  assert.equal(sent, 0);
});

Deno.test("an unreadable, empty, or opaque response cannot become a cutout", async () => {
  for (const bytes of [new Uint8Array(8), png(10, 10, "blank"), original]) {
    await assert.rejects(
      processPhoto(original, { remove: () => Promise.resolve(bytes) }),
      { code: "provider_unavailable" },
    );
  }
});

Deno.test("rejects a nearly opaque response that only shaved a corner", async () => {
  const warnings: string[] = [];
  const warn = console.warn;
  console.warn = (...args: unknown[]) => void warnings.push(args.join(" "));
  try {
    await assert.rejects(
      processPhoto(original, {
        remove: () => Promise.resolve(png(512, 256, "corner")),
      }),
      { code: "provider_unavailable" },
    );
  } finally {
    console.warn = warn;
  }
  // Hosted logs must explain the rejection with fractions, never image data.
  assert.match(warnings.join("\n"), /removed=0\.\d+ border=0\.\d+/);
});

Deno.test("provider adapters send a scrubbed image and only a thumbnail to vision", async () => {
  const source = new Uint8Array(original.length + 19);
  source.set(original.slice(0, 33));
  // A valid private text chunk between IHDR and IDAT.
  const view = new DataView(source.buffer);
  view.setUint32(33, 7);
  source.set(new TextEncoder().encode("tEXtgps\0one"), 37);
  view.setUint32(48, 0xc2139a2b);
  source.set(original.slice(33), 52);
  let uploaded: Uint8Array | undefined;
  let visionBytes: Uint8Array | undefined;
  const send: Send = async (url, init) => {
    if (String(url) === "https://remove.example/remove") {
      assert.equal(new Headers(init?.headers).get("x-api-key"), "remove-test");
      const file = (init?.body as FormData).get("image_file") as File;
      uploaded = new Uint8Array(await file.arrayBuffer());
      return new Response(cutout.slice(), {
        headers: { "Content-Type": "image/png" },
      });
    }
    assert.equal(String(url), "https://labels.example/completions");
    assert.equal(
      new Headers(init?.headers).get("authorization"),
      "Bearer vision-test",
    );
    const body = JSON.parse(init?.body as string);
    assert.equal(body.model, "mock-vision");
    const dataUrl =
      body.messages.at(-1).content.find((part: { type: string }) =>
        part.type === "image_url"
      ).image_url.url;
    visionBytes = Uint8Array.from(
      atob(dataUrl.split(",")[1]),
      (c) => c.charCodeAt(0),
    );
    return Response.json({
      choices: [{ message: { content: '{"category":"dress"}' } }],
    });
  };
  const env: Record<string, string> = {
    REMOVE_BG_API_KEY: "remove-test",
    REMOVE_BG_URL: "https://remove.example/remove",
    CLOTHING_VISION_API_KEY: "vision-test",
    CLOTHING_VISION_MODEL: "mock-vision",
    CLOTHING_VISION_URL: "https://labels.example/completions",
  };
  const result = await processPhoto(
    source,
    providerAdapters((key) => env[key], send),
  );
  assert.ok(uploaded);
  assert.deepEqual(uploaded, original);
  assert.deepEqual(visionBytes, result.thumbnail);
  assert.deepEqual(result.attributes, { category: "Dresses" });
});

Deno.test("cancels an oversized chunked response without reading to the end of the stream", async () => {
  let cancelled = false;
  const send = () =>
    Promise.resolve(
      new Response(
        new ReadableStream({
          pull(controller) {
            controller.enqueue(new Uint8Array(1024 * 1024));
          },
          cancel() {
            cancelled = true;
          },
        }),
      ),
    );
  const config = (name: string) =>
    name === "REMOVE_BG_API_KEY" ? "test" : undefined;
  await assert.rejects(processPhoto(original, providerAdapters(config, send)), {
    code: "provider_unavailable",
  });
  assert.equal(cancelled, true);
});

Deno.test("rejects a remover timeout or oversized response and keeps internal provider errors private", async () => {
  const config = (name: string) =>
    name === "REMOVE_BG_API_KEY" ? "test" : undefined;
  for (
    const [send, code] of [
      [
        () =>
          Promise.reject(new DOMException("sensitive detail", "TimeoutError")),
        "provider_timeout",
      ],
      [
        () =>
          Promise.resolve(new Response("sensitive detail", { status: 402 })),
        "provider_unavailable",
      ],
      [() =>
        Promise.resolve(
          new Response("excess", {
            headers: {
              "Content-Length": "6000000",
              "Content-Type": "image/png",
            },
          }),
        ), "provider_unavailable"],
    ] as const
  ) {
    await assert.rejects(
      processPhoto(original, providerAdapters(config, send)),
      { code, message: code },
    );
  }
});
