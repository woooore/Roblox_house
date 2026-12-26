// node render.mjs          → out/sample.mp4
// node render.mjs --stills → 몇 장면만 out/still_*.jpg 로 뽑아 확인
import http from "node:http"; import fs from "node:fs"; import path from "node:path"; import { spawn } from "node:child_process"; import puppeteer from "puppeteer-core";
const root = import.meta.dirname, FPS = 30, stills = process.argv.includes("--stills");
const times = process.argv.find(a => a.startsWith("--t="))?.slice(4).split(",").map(Number) ?? [0, 1.2, 2.3, 2.9, 3.4, 4.2, 5.6, 6.6, 7.12, 7.9];
const types = { ".js": "text/javascript", ".html": "text/html", ".css": "text/css", ".woff2": "font/woff2" };
const server = http.createServer((q, r) => {
  const f = path.join(root, decodeURIComponent(new URL(q.url, "http://x").pathname));
  if (!f.startsWith(root) || !fs.existsSync(f) || fs.statSync(f).isDirectory()) return r.writeHead(404).end();
  r.writeHead(200, { "content-type": types[path.extname(f)] ?? "application/octet-stream" }); fs.createReadStream(f).pipe(r);
}).listen(0, "127.0.0.1"); await new Promise(r => server.once("listening", r));
const exe = ["C:/Program Files/Google/Chrome/Application/chrome.exe", "C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe"].find(fs.existsSync);
const browser = await puppeteer.launch({ executablePath: exe, headless: true, args: ["--enable-gpu", "--ignore-gpu-blocklist"], protocolTimeout: 600000 });
try {
  const page = await browser.newPage();
  page.on("pageerror", e => console.error("오류:", e.message)); page.on("console", m => ["error", "warn"].includes(m.type()) && console.error(m.text()));
  await page.goto(`http://127.0.0.1:${server.address().port}/index.html`); await page.waitForFunction("window.ready", { timeout: 60000 });
  const frame = async t => Buffer.from((await page.evaluate(t => { renderAt(t); return document.querySelector("canvas").toDataURL("image/jpeg", .95); }, t)).split(",")[1], "base64");
  fs.mkdirSync(path.join(root, "out"), { recursive: true });
  if (stills) for (const t of times) fs.writeFileSync(path.join(root, "out", `still_${t.toFixed(2)}.jpg`), await frame(t));
  else {
    const n = Math.round(await page.evaluate("DURATION") * FPS);
    const ff = spawn("ffmpeg", ["-y", "-loglevel", "error", "-f", "image2pipe", "-c:v", "mjpeg", "-r", FPS, "-i", "-", "-i", "out/audio.wav", "-vf", "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p", "-c:v", "libx264", "-crf", "18", "-preset", "slow", "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", "-t", n / FPS, "out/sample.mp4"], { cwd: root, stdio: ["pipe", "inherit", "inherit"] });
    const done = new Promise((ok, no) => ff.on("close", c => c ? no(new Error("ffmpeg " + c)) : ok()));
    for (let i = 0; i < n; i++) { if (!ff.stdin.write(await frame(i / FPS))) await new Promise(r => ff.stdin.once("drain", r)); if (i % 60 === 0) console.log(i, "/", n); }
    ff.stdin.end(); await done; console.log("완성: out/sample.mp4");
  }
} finally { await browser.close(); server.close(); }
