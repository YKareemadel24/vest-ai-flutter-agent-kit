# 05 — Data Model and Supabase Schema Plan

This is a **logical schema specification** for coding agents. It is not a reviewed production migration. Create SQL migrations incrementally in Phase 2; test RLS with two users before deploying.

## Entities

| Table | Primary key / core fields | Purpose |
|---|---|---|
| `profiles` | `id uuid = auth.users.id`, `display_name`, `city_name`, `timezone`, `created_at` | User profile/local day context |
| `user_preferences` | `user_id uuid unique`, `presentation_style`, `coverage_mode`, `style_tags text[]`, `preferred_colors text[]`, `avoided_colors text[]`, `temperature_bias` | Explicit preferences |
| `wardrobe_items` | `id uuid`, `user_id`, `name`, `category`, `subcategory`, `description`, `original_image_path`, `cutout_image_path`, `thumbnail_image_path`, `primary_color_hex`, `color_hexes text[]`, `style_tags text[]`, `season_tags text[]`, `coverage_tags text[]`, `processing_status`, `created_at`, `updated_at` | Owned garments |
| `outfits` | `id uuid`, `user_id`, `source`, `score numeric nullable`, `reason jsonb`, `created_at` | Combination identity |
| `outfit_pieces` | `id uuid`, `outfit_id`, `item_id`, `slot`, `sort_order` | Outfit item associations |
| `planned_outfits` | `id uuid`, `user_id`, `outfit_id`, `local_date date`, `status`, `created_at`, `updated_at` | Calendar schedule |
| `wear_logs` | `id uuid`, `user_id`, `item_id`, `worn_local_date date`, `created_at` | Wears count/history |
| `processing_jobs` | `id uuid`, `user_id`, `item_id nullable`, `status`, `failure_code nullable`, `attempts`, `created_at`, `updated_at` | Async processing progress |

## Domain constraints

- `wardrobe_items.user_id`, `outfits.user_id`, `planned_outfits.user_id` and `wear_logs.user_id` reference the authenticated user.
- `outfit_pieces.outfit_id` and `item_id` must belong to **the same owner**. A foreign key alone is insufficient; validate in protected function and consider trigger enforcement.
- `unique(planned_outfits.user_id, planned_outfits.local_date)` — one current planned outfit per date. User explicitly confirms overwrite.
- `unique(outfit_pieces.outfit_id, outfit_pieces.item_id, outfit_pieces.slot)` — prevent accidental exact duplicates; may allow multiple accessories with separate order values.
- Category values: `top`, `bottom`, `footwear`, `outerwear`, `dress`, `accessory`, `headwear`. Subcategories free/bounded taxonomy (t-shirt, shirt, trousers, jeans, sneakers, boots, hijab, etc.).
- Do **not** treat gender as a property inferred from a photograph. Presentation and coverage are user preferences; clothing availability drives selection.
- Wear count should be derived from `wear_logs` or maintained by a trusted server trigger, not edited as a casual client numeric field.
- Delete item: decide between soft-delete and blocking deletion if scheduled outfits use it. Recommended MVP behavior: confirm and unschedule/mark affected outfits invalid; **never show orphaned garment imagery**.

## Ownership and RLS rules

Enable RLS on **every user-owned table**. Policies must enforce `auth.uid() = user_id`, with special treatment for `profiles.id`, join tables and server functions. Example (illustrative only):

```sql
alter table public.wardrobe_items enable row level security;
create policy "owner_can_read_items"
  on public.wardrobe_items for select to authenticated
  using (user_id = (select auth.uid()));
create policy "owner_can_insert_items"
  on public.wardrobe_items for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy "owner_can_update_items"
  on public.wardrobe_items for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
create policy "owner_can_delete_items"
  on public.wardrobe_items for delete to authenticated
  using (user_id = (select auth.uid()));
```

Do **not** blindly reuse this policy for `outfit_pieces`. Its ownership is indirect through `outfits`/`wardrobe_items`, and requires explicit membership checks on all CRUD paths. Treat SECURITY DEFINER functions with extra care (search_path, authorization, least privilege).

## Storage plan

- Private bucket: `wardrobe-media`.
- Object keys: `<auth-uid>/<item-id>/original.<ext>`, `cutout.png`, `thumb.webp`.
- Do not make wardrobe objects world-readable; use short-lived signed URLs or authenticated access.
- Implement upload size/type validation, image re-encode, and metadata/EXIF stripping server-side before public launch.
- When an item is deleted, schedule object cleanup; tests must verify one user cannot request another user's image path.

## Indexes / common queries

- `wardrobe_items(user_id, category, created_at desc)`.
- `planned_outfits(user_id, local_date)` unique index.
- `outfits(user_id, created_at desc)`.
- `wear_logs(user_id, item_id, worn_local_date desc)`.
- Do not over-index MVP tables; verify actual slow queries later.

## Sample seed (NOT copied product content)

Use 10–16 locally generated garments: black trousers, cream chinos, gray hoodie, pink tee, white shirt, sneakers, boots, black blazer, long skirt, lightweight cardigan, scarf/headwear, etc. Include several plausible colors and both complete and incomplete combinations.

## Client/service contract notes

- IDs: UUID strings.
- Timestamps: UTC ISO-8601. Scheduled days: `YYYY-MM-DD` **local date**.
- Color: `#RRGGBB` uppercase hex at normalized storage boundary.
- `processing_status`: `pending | processing | review_required | completed | failed`.
- `source`: `manual | rule_engine | ai_assisted`.
- Use explicit schema migrations; do not perform ad hoc schema changes in application startup.
