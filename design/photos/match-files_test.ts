import { assertEquals } from "jsr:@std/assert@1";
import { matchFiles } from "./match-files.ts";

const prompts = [{ id: "b1", fileName: "b1.png" }, { id: "l1", fileName: "l1.png" }, { id: "d1", fileName: "d1.png" }];

Deno.test("matchFiles sorts files into matched, unmatched, duplicates and missing", () => {
  const r = matchFiles([
    { id: "f1", name: "b1.png" },
    { id: "f2", name: "Gemini_Generated_Image_x.png" },
    { id: "f3", name: "l1.png" },
    { id: "f4", name: "l1.png" },
  ], prompts);
  assertEquals(r.matched, [{ recipe_id: "b1", file_id: "f1" }]);
  assertEquals(r.unmatched, ["Gemini_Generated_Image_x.png"]);
  assertEquals(r.duplicates, ["l1.png"]);
  assertEquals(r.missing, ["d1"]);
});

Deno.test("matchFiles accepts jpg and jpeg versions of the name", () => {
  const r = matchFiles([{ id: "f1", name: "b1.jpg" }, { id: "f2", name: "L1.JPEG" }, { id: "f3", name: "d1.png" }], prompts);
  assertEquals(r.matched.length, 3);
  assertEquals(r.missing, []);
});
