import { createClient } from "npm:@supabase/supabase-js@2";
import { processPhoto } from "./pipeline.ts";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, apikey, x-client-info, content-type",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
};
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const maxBytes = 5 * 1024 * 1024;
const bucketName = "wardrobe-media";
const errors: Record<string, [number, string]> = {
  unauthorized: [401, "Sign in again to process this photo."],
  invalid_request: [400, "Check the job or photo identifier."],
  method_not_allowed: [
    405,
    "Use POST to start processing or GET to check a job.",
  ],
  storage_not_owned: [403, "Choose a photo from this account and draft."],
  job_not_found: [404, "This job is unavailable."],
  photo_missing: [404, "Upload the original photo again."],
  item_exists: [409, "This wardrobe item has already been saved."],
  idempotency_conflict: [409, "Choose the photo again to start a new draft."],
  draft_expired: [410, "This draft expired. Choose the photo again."],
  file_too_large: [413, "The photo must be at most 5 MiB."],
  unsupported_media_type: [415, "Upload a PNG image."],
  rate_limited: [
    429,
    "The account processing limit was reached. Try later or continue manually.",
  ],
  attempts_exhausted: [
    429,
    "All attempts for this photo have been used. Continue manually.",
  ],
  processing_disabled: [
    503,
    "Server processing is disabled. Continue manually.",
  ],
  service_unavailable: [
    503,
    "Processing is unavailable. Try again or continue manually.",
  ],
};

export interface Job {
  id: string;
  user_id: string;
  client_item_id: string;
  original_path: string;
  updated_at: string;
  status: "processing" | "review_required" | "completed" | "failed";
  attempts: number;
  failure_code: string | null;
  cutout_path: string | null;
  thumbnail_path: string | null;
  suggested_attributes: Record<string, unknown> | null;
}
interface Start {
  client_item_id: string;
  idempotency_key: string;
  storage_path: string;
  retry: boolean;
}
interface Session {
  owner: string;
  read(id: string): Promise<Job | null>;
  claim(
    input: Start,
  ): Promise<{ job: Job; claimed: boolean } | { error: string }>;
  run(job: Job): Promise<void>;
}
interface MediaBackend {
  download(path: string): Promise<Blob>;
  upload(path: string, bytes: Uint8Array): Promise<void>;
  finish(
    job: Job,
    failure: string | null,
    cutout: string | null,
    thumbnail: string | null,
    attributes: Record<string, unknown> | null,
  ): Promise<boolean>;
  remove(paths: string[]): Promise<void>;
}

function view(job: Job) {
  const age = Date.now() - Date.parse(job.updated_at);
  if (job.status === "processing" && age >= 120_000) {
    return {
      job_id: job.id,
      status: "failed",
      failure_code: "processing_timeout",
    };
  }
  if (job.status === "review_required" && age >= 86_400_000) {
    return { job_id: job.id, status: "failed", failure_code: "draft_expired" };
  }
  if (job.status === "review_required" || job.status === "completed") {
    return {
      job_id: job.id,
      status: job.status,
      cutout_path: job.cutout_path,
      thumbnail_path: job.thumbnail_path,
      suggested_attributes: job.suggested_attributes,
    };
  }
  return { job_id: job.id, status: job.status, failure_code: job.failure_code };
}

async function readBody(request: Request): Promise<Partial<Start>> {
  const reader = request.body?.getReader();
  if (!reader) throw new Error();
  const bytes: number[] = [];
  try {
    while (true) {
      const { value, done } = await reader.read();
      if (done) break;
      if (bytes.length + value.length > 2048) {
        await reader.cancel();
        throw new Error();
      }
      bytes.push(...value);
    }
    const body = JSON.parse(new TextDecoder().decode(Uint8Array.from(bytes)));
    if (!body || typeof body !== "object" || Array.isArray(body)) {
      throw new Error();
    }
    return body;
  } finally {
    reader.releaseLock();
  }
}

export async function handle(
  request: Request,
  authenticate: (token: string) => Promise<Session | null>,
  defer: (task: Promise<void>) => void,
): Promise<Response> {
  const requestId = crypto.randomUUID();
  const reply = (data: unknown, status: number) =>
    Response.json(data, {
      status,
      headers: {
        ...cors,
        "Cache-Control": "no-store",
        "X-Request-Id": requestId,
      },
    });
  const reject = (code: string) => {
    const [status, message] = errors[code] ?? errors.service_unavailable;
    return reply({ error: { code, message, request_id: requestId } }, status);
  };
  if (request.method === "OPTIONS") {
    return new Response(null, { headers: cors, status: 204 });
  }
  if (!["GET", "POST"].includes(request.method)) {
    return reject("method_not_allowed");
  }
  const token = /^Bearer (\S+)$/i.exec(
    request.headers.get("Authorization") ?? "",
  )?.[1];
  if (!token) return reject("unauthorized");
  try {
    const session = await authenticate(token);
    if (!session) return reject("unauthorized");
    if (request.method === "GET") {
      const id = new URL(request.url).searchParams.get("job_id");
      if (!id || !uuid.test(id)) return reject("invalid_request");
      const job = await session.read(id);
      return job ? reply(view(job), 200) : reject("job_not_found");
    }
    const body = await readBody(request).catch(() => null);
    if (
      !body || typeof body.client_item_id !== "string" ||
      !uuid.test(body.client_item_id) ||
      typeof body.idempotency_key !== "string" ||
      !uuid.test(body.idempotency_key) ||
      (body.retry !== undefined && typeof body.retry !== "boolean")
    ) return reject("invalid_request");
    const path = session.owner + "/" + body.client_item_id + "/" +
      body.idempotency_key + ".png";
    if (path !== body.storage_path) return reject("storage_not_owned");
    const claim = await session.claim({
      client_item_id: body.client_item_id,
      idempotency_key: body.idempotency_key,
      storage_path: path,
      retry: body.retry === true,
    });
    if ("error" in claim) return reject(claim.error);
    if (claim.claimed) {
      // A lost database acknowledgement leaves a recoverable, time-limited lease.
      defer(
        session.run(claim.job).catch(() =>
          console.error("Clothing job interrupted", requestId)
        ),
      );
    }
    const result = view(claim.job);
    return reply(result, result.status === "processing" ? 202 : 200);
  } catch {
    return reject("service_unavailable");
  }
}

export async function runJob(
  job: Job,
  media: MediaBackend,
  process = processPhoto,
) {
  const prefix = job.user_id + "/" + job.client_item_id + "/";
  const cutout = prefix + crypto.randomUUID() + ".png";
  const thumbnail = prefix + crypto.randomUUID() + ".png";
  const uploaded: string[] = [];
  let attributes: Record<string, unknown> | null = null;
  let failure: string | null = null;
  try {
    const original = await media.download(job.original_path);
    if (original.size > maxBytes) throw { code: "file_too_large" };
    if (original.type.split(";")[0] !== "image/png") {
      throw { code: "unsupported_media_type" };
    }
    const output = await process(new Uint8Array(await original.arrayBuffer()));
    for (
      const [path, bytes] of [[cutout, output.cutout], [
        thumbnail,
        output.thumbnail,
      ]] as const
    ) {
      if (!bytes.length || bytes.length > maxBytes) {
        throw { code: "invalid_output" };
      }
      await media.upload(path, bytes);
      uploaded.push(path);
    }
    attributes = output.attributes;
  } catch (error) {
    const code = (error as { code?: string } | null)?.code ?? "";
    failure = [
        "invalid_image",
        "unsupported_media_type",
        "file_too_large",
        "provider_timeout",
        "invalid_output",
        "provider_unavailable",
        "photo_missing",
        "storage_unavailable",
      ].includes(code)
      ? code
      : "provider_unavailable";
  }
  // If the commit's response is lost it may have succeeded. Only remove
  // unreferenced files after a definite rejection; age-gated cleanup covers the rest.
  const accepted = await media.finish(
    job,
    failure,
    failure ? null : cutout,
    failure ? null : thumbnail,
    attributes,
  );
  if ((!accepted || failure) && uploaded.length > 0) {
    await media.remove(uploaded);
  }
}

async function authenticate(token: string): Promise<Session | null> {
  const url = Deno.env.get("SUPABASE_URL")!;
  const publicKey = Deno.env.get("SUPABASE_ANON_KEY") ??
    Deno.env.get("SUPABASE_PUBLISHABLE_KEY")!;
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ??
    Deno.env.get("SUPABASE_SECRET_KEY")!;
  const auth = { persistSession: false, autoRefreshToken: false };
  const caller = createClient(url, publicKey, {
    auth,
    global: { headers: { Authorization: "Bearer " + token } },
  });
  const { data: { user }, error } = await caller.auth.getUser(token);
  if (error || !user) return null;
  const admin = createClient(url, serviceKey, { auth });
  const bucket = caller.storage.from(bucketName);
  const backend: MediaBackend = {
    async download(path) {
      const { data, error } = await bucket.download(path);
      if (error || !data) throw { code: "storage_unavailable" };
      return data;
    },
    async upload(path, bytes) {
      const { error } = await bucket.upload(path, bytes, {
        contentType: "image/png",
        upsert: false,
      });
      if (error) throw { code: "storage_unavailable" };
    },
    async finish(job, failure, cutout, thumbnail, attributes) {
      const { data, error } = await admin.rpc("finish_clothing_job", {
        owner_id: user.id,
        job_id: job.id,
        attempt: job.attempts,
        failure,
        cutout,
        thumbnail,
        attributes,
      });
      if (error) throw error;
      return data === true;
    },
    async remove(paths) {
      const { error } = await bucket.remove(paths);
      if (error) throw error;
    },
  };
  return {
    owner: user.id,
    async read(id) {
      const { data, error } = await caller.from("processing_jobs").select("*")
        .eq("user_id", user.id).eq("id", id).maybeSingle();
      if (error) throw error;
      return data as Job | null;
    },
    async claim(input) {
      const { data, error } = await admin.rpc("claim_clothing_job", {
        owner_id: user.id,
        item_id: input.client_item_id,
        photo_key: input.idempotency_key,
        source_path: input.storage_path,
        retry: input.retry,
        processing_enabled:
          Deno.env.get("CLOTHING_PROCESSING_ENABLED") === "true",
      });
      if (error) throw error;
      return data;
    },
    run: (job) => runJob(job, backend),
  };
}

declare const EdgeRuntime: { waitUntil(task: Promise<void>): void };
if (typeof EdgeRuntime !== "undefined" || import.meta.main) {
  Deno.serve((request) =>
    handle(request, authenticate, (task) => {
      if (typeof EdgeRuntime !== "undefined") EdgeRuntime.waitUntil(task);
    })
  );
}
