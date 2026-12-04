import http from "node:http";
import fs from "node:fs";
import path from "node:path";
import { chromium } from "playwright-core";

const distDir = path.resolve("dist");
const mime = {
  ".html": "text/html",
  ".js": "application/javascript",
  ".css": "text/css",
  ".json": "application/json",
};

const server = http.createServer((req, res) => {
  const urlPath = (req.url || "/").split("?")[0];
  let filePath = path.join(distDir, urlPath === "/" ? "index.html" : urlPath);
  if (!fs.existsSync(filePath) || fs.statSync(filePath).isDirectory()) {
    filePath = path.join(distDir, "index.html");
  }
  const ext = path.extname(filePath);
  res.writeHead(200, {
    "Content-Type": mime[ext] || "application/octet-stream",
    Connection: "close",
  });
  fs.createReadStream(filePath).pipe(res);
});

async function run() {
  await new Promise((resolve) => server.listen(4182, "127.0.0.1", resolve));
  const browser = await chromium.launch({
    executablePath: "C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe",
    headless: true,
  });

  const consoleErrors = [];
  try {
    const context = await browser.newContext({ viewport: { width: 1440, height: 900 } });
    const page = await context.newPage();
    page.on("pageerror", (e) => consoleErrors.push(e.message));
    page.on("console", (msg) => {
      if (msg.type() === "error") consoleErrors.push(msg.text());
    });

    await page.goto("http://127.0.0.1:4182/", { waitUntil: "networkidle" });
    await page.waitForSelector("#feature-count");

    const countText = await page.textContent("#feature-count");
    if (!countText?.includes("152 of 152")) {
      throw new Error(`Unexpected feature count: ${countText}`);
    }

    await page.fill("#feature-search", "Taglish");
    const filteredText = await page.textContent("#feature-count");
    if (!filteredText?.includes("Showing 3 of 152")) {
      throw new Error(`Unexpected Taglish filter count: ${filteredText}`);
    }

    const bodyText = await page.textContent("body");
    if (!bodyText?.includes("APK Pending Owner Release Signing")) {
      throw new Error("Missing honest APK pending signing state");
    }
    if (!bodyText?.includes("Add to Home Screen")) {
      throw new Error("Missing iPhone/iPad Safari Add to Home Screen guide");
    }
    if (!bodyText?.includes("Donation QRs are disabled")) {
      throw new Error("Missing disabled-by-default donation notice");
    }

    await page.setViewportSize({ width: 390, height: 844 });
    const overflow = await page.evaluate(
      () => document.documentElement.scrollWidth > document.documentElement.clientWidth
    );
    if (overflow) {
      throw new Error("Horizontal overflow detected at 390px mobile width");
    }

    await page.goto("http://127.0.0.1:4182/downloads-check", { waitUntil: "networkidle" });
    await page.waitForSelector("#feature-count");

    if (consoleErrors.length > 0) {
      throw new Error(`Console/page errors: ${consoleErrors.join("; ")}`);
    }

    console.log("PLAYWRIGHT E2E PASSED: Desktop(1440x900), Mobile(390x844), Search(152), SPA Routing, 0 console errors.");
  } finally {
    await browser.close();
    server.closeAllConnections?.();
    server.close();
  }
}

run().catch((err) => {
  console.error("E2E FAILED:", err);
  process.exit(1);
});
