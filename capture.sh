#!/usr/bin/env bash
set -euo pipefail

: "${CAPTURE_URL:?Set CAPTURE_URL}" 
: "${CAPTURE_DIR:?Set CAPTURE_DIR}"
cd "$(/usr/bin/dirname "$0")"

mkdir -p "$CAPTURE_DIR"

/usr/bin/time -p node <<'EOF'
const fs = require('fs');
const path = require('path');

const url = process.env.CAPTURE_URL;
const output = process.env.CAPTURE_DIR;
const runtime = path.join(process.env.HOME, '.local/share/omgithub-playwright');

let browser;
let exitCode = 0;

const transient = (error) => {
  error.exitCode = 75;
  throw error;
};

(async () => {
  let chromium;
  let config;
  try {
    const { createRequire } = require('module');
    const requirePlaywright = createRequire(path.join(runtime, 'package.json'));
    chromium = requirePlaywright('playwright').chromium;
    config = JSON.parse(fs.readFileSync(path.join(runtime, process.platform === 'darwin' ? 'metal.json' : 'linux.json'), 'utf8'));
  } catch (error) {
    transient(error);
  }

  if (process.platform === 'linux') {
    try {
      process.env.DISPLAY ||= ':' + fs.readFileSync(path.join(runtime, 'display'), 'utf8').trim();
    } catch (error) {
      transient(error);
    }
  }

  try {
    browser = await chromium.launch({ ...config.browser.launchOptions, timeout: 30000 });
  } catch (error) {
    transient(error);
  }

  for (const [name, width, height] of [['desktop', 1440, 900], ['mobile', 390, 844]]) {
    let page;
    try {
      page = await browser.newPage({ viewport: { width, height } });
      page.setDefaultTimeout(30000);

      const failures = [];
      page.on('pageerror', error => failures.push(error.message));
      page.on('response', response => {
        if (response.status() >= 400) {
          try {
            if (new URL(response.url()).origin === new URL(url).origin) {
              failures.push(`HTTP ${response.status()}: ${response.url()}`);
            }
          } catch (_) {}
        }
      });

      let response;
      try {
        response = await page.goto(url, { waitUntil: 'load', timeout: 45000 });
      } catch (error) {
        if (error.name === 'TimeoutError' || /net::|navigation|ERR_/i.test(error.message)) transient(error);
        throw error;
      }

      if (!response || !response.ok()) {
        const status = response?.status() || 0;
        const error = new Error(`HTTP ${status} loading preview: ${url}`);
        error.exitCode = !response || [408, 429, 500, 502, 503, 504].includes(status) ? 75 : 1;
        throw error;
      }

      await page.locator('#title, body').first().waitFor({ state: 'visible', timeout: 30000 });
      await page.waitForFunction(() => document.fonts.status === 'loaded', null, { timeout: 30000 });
      await page.waitForTimeout(1200);

      const candidate = page.locator('#startBtn');
      if (await candidate.isVisible().catch(() => false)) {
        await candidate.click({ timeout: 5000 }).catch(() => {});
        await page.waitForTimeout(800);
      }

      await page.screenshot({
        path: path.join(output, `final-${name}.png`),
        fullPage: true,
        timeout: 30000
      });

      if (failures.length) {
        throw new Error(`Rendering defects detected: ${failures.join('; ')}`);
      }
      console.log(`Captured ${name}: ${width}x${height}`);
    } catch (error) {
      if (!error.exitCode) error.exitCode = 1;
      throw error;
    } finally {
      if (page) await page.close().catch(() => {});
    }
  }
})().catch(error => {
  console.error(error.stack || error.message || error);
  exitCode = error.exitCode || 1;
}).finally(async () => {
  if (browser) {
    await browser.close().catch(error => {
      console.error(error);
      exitCode ||= 75;
    });
  }
  process.exit(exitCode);
});
EOF
