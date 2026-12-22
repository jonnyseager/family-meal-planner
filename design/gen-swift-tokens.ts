// Writes ios/MealPlanner/Design/Tokens.swift from design/tokens.json.
// Run: deno run --allow-read --allow-write design/gen-swift-tokens.ts
import { failures, type Tokens } from "./check-contrast.ts";

const header = "// Generated from design/tokens.json by design/gen-swift-tokens.ts. Do not edit.";
const spaceNames = ["xs", "s", "m", "l", "xl", "xxl"];
const hex = (value: string) => `0x${value.slice(1)}`;

export function swiftTokens(t: Tokens): string {
  const keys = Object.keys(t.color);
  const people = keys.filter((k) => /^person\d+$/.test(k))
    .sort((a, b) => Number(a.slice(6)) - Number(b.slice(6)));
  // Which initials take dark text comes from the contrast-checked pairs.
  const darkText = people.flatMap((person, i) =>
    t.pairs.some((p) => p.fg === "onPersonDark" && p.bg === person) ? [i] : []
  );
  const radius = t.radius as Record<string, number>;
  const space = t.space as number[];

  return `${header}
import SwiftUI
import UIKit

enum Palette {
${keys.map((k) => `    static let ${k} = dynamic(${hex(t.color[k].light)}, ${hex(t.color[k].dark)})`).join("\n")}

    /// Person colours in family order.
    static let people: [Color] = [${people.join(", ")}]

    /// Text colour for an initial on \`people[index]\`. Indexes wrap.
    static func onPerson(_ index: Int) -> Color {
        let count = people.count
        return [${darkText.join(", ")}].contains((index % count + count) % count) ? onPersonDark : onPersonLight
    }

    private static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { uiColor($0.userInterfaceStyle == .dark ? dark : light) })
    }

    private static func uiColor(_ rgb: UInt32) -> UIColor {
        UIColor(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }
}

enum Radius {
${Object.entries(radius).map(([k, v]) => `    static let ${k}: CGFloat = ${v}`).join("\n")}
}

enum Space {
${space.map((v, i) => `    static let ${spaceNames[i]}: CGFloat = ${v}`).join("\n")}
}
`;
}

if (import.meta.main) {
  const t: Tokens = JSON.parse(await Deno.readTextFile(new URL("./tokens.json", import.meta.url)));
  const failing = failures(t);
  if (failing.length) {
    console.error(`Contrast fails, Tokens.swift not written: ${JSON.stringify(failing)}`);
    Deno.exit(1);
  }
  await Deno.writeTextFile(new URL("../ios/MealPlanner/Design/Tokens.swift", import.meta.url), swiftTokens(t));
}
