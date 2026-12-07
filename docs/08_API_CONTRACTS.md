# 08 — Proposed API / Backend Contracts

These endpoints are **proposed**, not observed from the reference. Implement as authenticated Supabase Edge Functions (or equivalent service) when the matching phase arrives. Supabase tables can use the SDK with RLS; don't create redundant CRUD endpoints unless necessary.

## Global rules

- Client sends Supabase auth token; function verifies identity. Never trust `user_id` supplied in JSON over token identity.
- JSON responses use `snake_case`, typed error codes and status codes.
- Date fields are `YYYY-MM-DD` for calendar local dates. Date-times are UTC ISO-8601. API makes user timezone explicit.
- Server provider credentials stored in server secret manager/environment, never Flutter app.
- Correlation/request ID and idempotency key for mutation retries.
- Rate-limit paid AI processing per account and guard against runaway costs.

## `POST /functions/v1/process-clothing`

Initiates processing of an **already uploaded private image**. Request:

```json
{
  "storage_path": "user-uuid/item-uuid/photo-uuid.png",
  "client_item_id": "item-uuid",
  "idempotency_key": "photo-uuid",
  "retry": false
}
```

Response 202:

```json
{
  "job_id": "job-uuid",
  "status": "processing"
}
```

Reuse the item and photo UUIDs after a lost response. An explicit retry sets `retry` to true. Changing the photo starts a new draft key.

Errors: `401 unauthorized`, `403 storage_not_owned`, `413 file_too_large`, `415 unsupported_media_type`, `429 rate_limited`, `503 processing_disabled`. Worker failures are returned by polling with status `failed` and a safe `failure_code`.

## `GET /functions/v1/process-clothing?job_id=...`

Response 200:

```json
{
  "job_id": "job-uuid",
  "status": "review_required",
  "cutout_path": "user-uuid/item-uuid/cutout-uuid.png",
  "thumbnail_path": "user-uuid/item-uuid/thumbnail-uuid.png",
  "suggested_attributes": {
    "name": "Pink crew-neck tee",
    "category": "Tops",
    "subcategory": "t-shirt",
    "primary_color_hex": "#E8A0BE",
    "style_tags": ["casual"],
    "coverage_tags": ["short_sleeve"]
  }
}
```

The client polls the owner-scoped job with backoff. Saving the reviewed cutout through the existing wardrobe transaction marks the job completed. Choosing a different photo keeps the selected image and leaves the unused processing artifacts eligible for cleanup.

## `POST /functions/v1/recommend-outfits` (optional later)

The MVP **pure Dart rules engine** may run on client and requires no function. If running on server later, use equivalent contract:

```json
{
  "local_date": "2026-11-28",
  "timezone": "Africa/Cairo",
  "occasion": "casual",
  "exclude_item_ids": [],
  "max_results": 3
}
```

200 response:

```json
{
  "recommendations": [
    {
      "candidate_id": "nonpersisted-candidate-id",
      "pieces": [{"slot": "top", "item_id": "uuid-top"}, {"slot": "bottom", "item_id": "uuid-bottom"}, {"slot": "footwear", "item_id": "uuid-shoes"}],
      "score": 86,
      "reason_codes": ["color_neutral_balance", "weather_lightweight"],
      "weather_status": "available"
    }
  ],
  "weather": {"status": "available", "source": "provider", "temperature_c": 23}
}
```

Item IDs must be validated against the authenticated user's wardrobe before returning/saving.

## `POST /functions/v1/plan-outfits` (server scheduling, optional)

```json
{
  "start_local_date": "2026-11-28",
  "timezone": "Africa/Cairo",
  "days": 10,
  "overwrite": false,
  "idempotency_key": "plan-2026-11-28-user-uuid"
}
```

Return each day with `status=planned|preserved|no_valid_outfit|failed`, any `outfit_id`, and `weather_status`. Do not report success for an unsaved day. Keep transactional/idempotent semantics and don't overwrite existing manual plans by default.

## Weather adapter data (internal)

```json
{
  "local_date": "2026-11-28",
  "city": "Cairo",
  "timezone": "Africa/Cairo",
  "high_c": 24,
  "low_c": 16,
  "rain_probability": 0.05,
  "condition": "partly_cloudy",
  "source": "weather_provider",
  "retrieved_at": "2026-11-18T16:00:00Z"
}
```

**Example only, not an actual forecast.** Beyond provider horizon, return `null/forecast_unavailable`; never fabricate 10-day data.

## Error envelope

```json
{
  "error": {
    "code": "no_valid_outfit",
    "message": "Add footwear to receive a complete suggestion",
    "request_id": "request-id"
  }
}
```

Client displays actionable errors; raw third-party provider errors and secrets never reach UI.
