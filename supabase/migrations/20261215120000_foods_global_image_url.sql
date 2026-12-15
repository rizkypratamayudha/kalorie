-- Adds an optional product photo URL to the shared food catalog. Open Food
-- Facts rows cached by the barcode-lookup function store an https product
-- image here; TKPI rows leave it null and the client falls back to an
-- illustrative thumbnail.

alter table public.foods_global add column if not exists image_url text;
