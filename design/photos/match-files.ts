// Matches Drive files to recipes by name (b1.png, b1.jpg or b1.jpeg, any case).
// Nothing is uploaded unless unmatched, duplicates and missing are all empty.
export type DriveFile = { id: string; name: string };
export type MatchResult = {
  matched: { recipe_id: string; file_id: string }[];
  unmatched: string[];
  duplicates: string[];
  missing: string[];
};

export function matchFiles(files: DriveFile[], prompts: { id: string; fileName: string }[]): MatchResult {
  const ids = new Map(prompts.map((p) => [p.id.toLowerCase(), p.id]));
  const seen = new Map<string, DriveFile>();
  const r: MatchResult = { matched: [], unmatched: [], duplicates: [], missing: [] };
  for (const f of files) {
    const m = f.name.toLowerCase().match(/^([a-z0-9]+)\.(png|jpe?g|webp)$/);
    const id = m && ids.get(m[1]);
    if (!id) { r.unmatched.push(f.name); continue; }
    if (seen.has(id)) { if (!r.duplicates.includes(f.name)) r.duplicates.push(f.name); continue; }
    seen.set(id, f);
  }
  for (const p of prompts) {
    const f = seen.get(p.id);
    if (!f) r.missing.push(p.id);
    else if (!r.duplicates.some((d) => d.toLowerCase().startsWith(`${p.id.toLowerCase()}.`))) r.matched.push({ recipe_id: p.id, file_id: f.id });
  }
  return r;
}
