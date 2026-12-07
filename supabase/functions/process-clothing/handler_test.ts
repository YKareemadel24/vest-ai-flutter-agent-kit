import { deepEqual, equal, match, rejects } from "node:assert/strict";
import { handle, type Job, runJob } from "./index.ts";

const id = "11111111-1111-4111-8111-111111111111";
const owner = "22222222-2222-4222-8222-222222222222";
const key = "33333333-3333-4333-8333-333333333333";
const path = owner + "/" + id + "/" + key + ".png";
const job: Job = {
  id: key,
  client_item_id: id,
  user_id: owner,
  status: "processing",
  attempts: 1,
  updated_at: new Date().toISOString(),
  original_path: path,
  failure_code: null,
  cutout_path: null,
  thumbnail_path: null,
  suggested_attributes: null,
};
const input = { client_item_id: id, idempotency_key: key, storage_path: path };
const url = "https://example.test/process-clothing";
const headers = { authorization: "Bearer valid" };
function post(body: unknown, token = headers) {
  return new Request(url, {
    method: "POST",
    headers: token,
    body: JSON.stringify(body),
  });
}
function handler() {
  const state = {
    allowsWorker: true,
    reads: 0,
    claims: 0,
    workers: 0,
    result: { ...job } as Job | null,
  };
  return {
    state,
    send: (request: Request) =>
      handle(request, async (token) =>
        token !== "valid" ? null : ({
          owner,
          read: () => {
            state.reads++;
            return Promise.resolve(state.result);
          },
          claim: () => {
            state.claims++;
            return Promise.resolve({ job, claimed: state.allowsWorker });
          },
          run: () => {
            state.workers++;
            return Promise.resolve();
          },
        }), () => {}),
  };
}

Deno.test("requires a verified user, canonical source and well-formed inputs before work", async () => {
  const { state, send } = handler();
  for (
    const req of [
      new Request(url),
      post(input, { authorization: "Bearer forged" }),
    ]
  ) equal((await send(req)).status, 401);
  for (
    const storage_path of [
      path.replace(owner, id),
      path + "/../original.png",
      path.replace(key, id),
    ]
  ) {
    const response = await send(post({ ...input, storage_path }));
    equal(response.status, 403);
    equal((await response.json()).error.code, "storage_not_owned");
  }
  for (
    const body of [null, {}, { ...input, idempotency_key: 1 }, {
      ...input,
      retry: "true",
    }, { ...input, padding: "x".repeat(3000) }]
  ) {
    equal((await send(post(body))).status, 400);
  }
  equal(state.claims, 0);
  equal(state.workers, 0);
});

Deno.test("returns a job immediately and defers only the claimed attempt", async () => {
  const { state, send } = handler();
  equal((await send(post(input))).status, 202);
  state.allowsWorker = false;
  const replay = await send(post({ ...input, retry: true }));
  equal((await replay.json()).job_id, job.id);
  equal(state.workers, 1);
});

Deno.test("polling reports owner-visible results, timeouts, and draft expiration", async () => {
  const { state, send } = handler();
  const get = () => send(new Request(url + "?job_id=" + key, { headers }));
  state.result = {
    ...job,
    updated_at: new Date(Date.now() - 125_000).toISOString(),
  };
  equal((await (await get()).json()).failure_code, "processing_timeout");
  state.result = {
    ...job,
    status: "review_required",
    cutout_path: "cutout",
    thumbnail_path: "thumb",
    suggested_attributes: { name: "Coat" },
  };
  deepEqual(await (await get()).json(), {
    job_id: key,
    status: "review_required",
    cutout_path: "cutout",
    thumbnail_path: "thumb",
    suggested_attributes: { name: "Coat" },
  });
  state.result.updated_at = "2020-01-01T00:00:00Z";
  equal((await (await get()).json()).failure_code, "draft_expired");
  state.result = null;
  equal((await get()).status, 404);
  equal(state.workers, 0);
});

const bytes = new Uint8Array([1, 2, 3]);
const result = {
  cutout: bytes,
  thumbnail: bytes,
  attributes: { category: "Tops" },
};
function storage() {
  const uploads: string[] = [];
  const removed: string[] = [];
  const finishes: unknown[][] = [];
  const backend = {
    download: () => Promise.resolve(new Blob([bytes], { type: "image/png" })),
    upload: (path: string) => {
      uploads.push(path);
      return Promise.resolve();
    },
    finish: (...values: unknown[]) => {
      finishes.push(values);
      return Promise.resolve(true);
    },
    remove: (paths: string[]) => {
      removed.push(...paths);
      return Promise.resolve();
    },
  };
  return { backend, uploads, removed, finishes };
}

Deno.test("publishes both private outputs with independent attempt-specific names", async () => {
  const { backend, uploads, finishes, removed } = storage();
  await runJob(job, backend, () => Promise.resolve(result));
  equal(uploads.length, 2);
  equal(new Set([path, ...uploads]).size, 3);
  for (const upload of uploads) {
    match(upload, new RegExp("^" + owner + "/" + id + "/[a-f0-9-]{36}\\.png$"));
  }
  deepEqual(finishes, [[job, null, ...uploads, result.attributes]]);
  deepEqual(removed, []);
});

Deno.test("a partial write or stale worker never publishes a successful result", async () => {
  const { backend, uploads, finishes, removed } = storage();
  const upload = backend.upload;
  backend.upload = async (path) => {
    if (uploads.length) throw { code: "storage_unavailable" };
    await upload(path);
  };
  await runJob(job, backend, () => Promise.resolve(result));
  deepEqual(finishes, [[job, "storage_unavailable", null, null, null]]);
  deepEqual(removed, uploads);
  const stale = storage();
  stale.backend.finish = () => Promise.resolve(false);
  await runJob(job, stale.backend, () => Promise.resolve(result));
  deepEqual(stale.removed, stale.uploads);
});

Deno.test("lost commit acknowledgement preserves possibly published files", async () => {
  const { backend, uploads, removed } = storage();
  backend.finish = () => Promise.reject(new Error("network"));
  await rejects(runJob(job, backend, () => Promise.resolve(result)));
  equal(uploads.length, 2);
  equal(removed.length, 0);
});

Deno.test("declared MIME and size checked before providers, failures expose only safe codes", async () => {
  for (
    const [blob, code] of [
      [new Blob([bytes], { type: "text/plain" }), "unsupported_media_type"],
      [
        new Blob([new Uint8Array(5242881)], { type: "image/png" }),
        "file_too_large",
      ],
    ] as const
  ) {
    const { backend, finishes } = storage();
    backend.download = () => Promise.resolve(blob);
    let calls = 0;
    await runJob(job, backend, () => {
      calls++;
      return Promise.resolve(result);
    });
    equal(calls, 0);
    equal(finishes[0][1], code);
  }
  const { backend, finishes } = storage();
  await runJob(
    job,
    backend,
    () => Promise.reject(new Error("third-party detail")),
  );
  equal(finishes[0][1], "provider_unavailable");
});
