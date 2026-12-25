// Builds the web app into build/web: what the browser opens and the Windows app carries.
//
//   node tool/build_web.mjs [more options for "flutter build web"]
//
// A browser has no font Flutter can draw Thai with, so Flutter would fetch one from Google each time
// the app opens. This puts Anuphan (SIL Open Font License) in its place, under the name of the font
// Flutter asks for. The phone app is not touched: Android and iOS have their own.
import { spawnSync } from "node:child_process";
import { copyFileSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";

const root = resolve(import.meta.dirname, "..");
const args = ["build", "web", "--no-web-resources-cdn", ...process.argv.slice(2)];
// A whole command line, because flutter is a .bat file on Windows and only a shell starts those.
const built = spawnSync(["flutter", ...args].join(" "), { cwd: root, stdio: "inherit", shell: true });
if (built.status !== 0) process.exit(built.status ?? 1);

const assets = join(root, "build", "web", "assets");
const list = join(assets, "FontManifest.json");
const fonts = JSON.parse(readFileSync(list, "utf8")).filter((font) => font.family !== "Roboto");
mkdirSync(join(assets, "web_font"), { recursive: true });
for (const file of ["Anuphan.ttf", "OFL.txt"]) copyFileSync(join(root, "tool", "web_font", file), join(assets, "web_font", file));
fonts.push({ family: "Roboto", fonts: [{ asset: "web_font/Anuphan.ttf" }] });
writeFileSync(list, JSON.stringify(fonts));
