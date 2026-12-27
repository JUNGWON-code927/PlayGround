#!/usr/bin/env bash
set -euo pipefail

: "${CAPTURE_URL:?Set CAPTURE_URL}" 
: "${CAPTURE_DIR:?Set CAPTURE_DIR}"
mkdir -p "$CAPTURE_DIR"

runtime="$HOME/.local/share/omgithub-playwright"
node - "$runtime" "$CAPTURE_URL" "$CAPTURE_DIR" <<'NODE'
(async () => {
const fs = require('fs');
const path = require('path');
const { createRequire } = require('module');
const runtime = process.argv[2];
const url = process.argv[3];
const output = process.argv[4];

let chromium;
try {
  const require = createRequire(path.join(runtime, 'package.json'));
  ({ chromium } = require('playwright'));
} catch (error) {
  console.error('Capture infrastructure unavailable:', error.message);
  process.exit(75);
}

let browser;
try {
  const platformConfig = path.join(runtime, process.platform === 'darwin' ? 'metal.json' : 'linux.json');
  const config = JSON.parse(fs.readFileSync(platformConfig, 'utf8'));
  if (process.platform === 'linux') {
    process.env.DISPLAY ||= ':' + fs.readFileSync(path.join(runtime, 'display'), 'utf8').trim();
  }
  browser = await chromium.launch({ ...config.browser.launchOptions, timeout: 30000 });

  for (const [name, width, height] of [['desktop', 1440, 900], ['mobile', 390, 844]]) {
    const context = await browser.newContext({
      viewport: { width, height },
      isMobile: name === 'mobile',
      hasTouch: name === 'mobile',
      deviceScaleFactor: 1
    });
    const page = await context.newPage();
    page.setDefaultTimeout(30000);

    const errors = [];
    page.on('pageerror', error => errors.push(error.message));
    const response = await page.goto(url, { waitUntil: 'domcontentloaded', timeout: 45000 });
    if (!response || !response.ok()) {
      const status = response?.status() || 0;
      console.error(`HTTP ${status} loading preview`);
      process.exit([408,429,500,502,503,504].includes(status) ? 75 : 1);
    }

    await page.waitForFunction(() => document.querySelector('#begin') && document.querySelector('canvas'), null, { timeout: 30000 });
    await page.waitForTimeout(1800);

    const begin = page.locator('#begin');
    if (await begin.isVisible()) await begin.click({ timeout: 5000 });
    await page.waitForTimeout(800);

    await page.screenshot({ path: path.join(output, `final-${name}.png`), timeout: 30000 });
    await context.close();

    if (errors.length) {
      console.error(`Page errors: ${errors.join('; ')}`);
      process.exit(1);
    }
  }
} catch (error) {
  const transient = error.name === 'TimeoutError' || error.name === 'TargetClosedError' || /browser|launch|display|socket|ECONN/i.test(error.message);
  console.error(error.stack || error.message);
  process.exit(transient ? 75 : 1);
} finally {
  if (browser) await browser.close().catch(() => {});
}
})();
NODE
