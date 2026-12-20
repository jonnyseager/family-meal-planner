// WCAG 2.x contrast checks for design/tokens.json. Run: deno run --allow-read design/check-contrast.ts
export type Tokens = {
  color: Record<string, { light: string; dark: string }>;
  pairs: { fg: string; bg: string; use: "text" | "large" }[];
  [k: string]: unknown;
};
export type Failure = { fg: string; bg: string; use: "text" | "large"; mode: "light" | "dark"; ratio: number };

function luminance(hex: string): number {
  const [r, g, b] = [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255)
    .map((c) => (c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4));
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

export function contrastRatio(a: string, b: string): number {
  const [hi, lo] = [luminance(a), luminance(b)].sort((x, y) => y - x);
  return (hi + 0.05) / (lo + 0.05);
}

export function failures(t: Tokens): Failure[] {
  const out: Failure[] = [];
  for (const p of t.pairs) {
    for (const mode of ["light", "dark"] as const) {
      const ratio = contrastRatio(t.color[p.fg][mode], t.color[p.bg][mode]);
      if (ratio < (p.use === "text" ? 4.5 : 3)) out.push({ ...p, mode, ratio: Math.round(ratio * 100) / 100 });
    }
  }
  return out;
}

if (import.meta.main) {
  const t: Tokens = JSON.parse(await Deno.readTextFile(new URL("./tokens.json", import.meta.url)));
  for (const p of t.pairs) {
    const r = (m: "light" | "dark") => contrastRatio(t.color[p.fg][m], t.color[p.bg][m]).toFixed(2);
    console.log(`${p.fg} on ${p.bg} (${p.use}): light ${r("light")}, dark ${r("dark")}`);
  }
  const f = failures(t);
  console.log(f.length ? `${f.length} failing` : "all pass");
  if (f.length) Deno.exit(1);
}
