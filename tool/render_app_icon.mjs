// 앱 아이콘(헤일로)의 flutter_launcher_icons 입력 이미지(PNG) 생성 스크립트.
//
// 실행: node tool/render_app_icon.mjs
// 이후: dart run flutter_launcher_icons
//
// 원뿔 그라디언트·블러 효과를 쓰기 위해 HTML/CSS로 그린 뒤 로컬 Chrome의
// headless 스크린샷으로 렌더링. Chrome 경로가 다르면 CHROME 환경 변수로 지정.

import { execFileSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const SIZE = 1024;
const OUT_DIR = resolve('assets/icon');
const CHROME =
  process.env.CHROME ??
  'C:/Program Files/Google/Chrome/Application/chrome.exe';

// 앱 테마(lib/theme/app_colors.dart) 기반 색상과 강조용 핑크.
const C = {
  mint: '#00D4AA',
  purple: '#7B2FFF',
  pink: '#FF4FD8',
  bgCenter: '#1C1236',
  bgEdge: '#08080F',
};

// Android 적응형 아이콘은 108dp 중 가운데 72dp만 보이므로 전경을 축소.
const ADAPTIVE_SCALE = 0.78;

/** 어두운 배경. 가운데가 살짝 밝은 보라색. */
const BACKGROUND = `<div class="layer" style="background:
  radial-gradient(circle at 50% 45%, ${C.bgCenter} 0%, ${C.bgEdge} 72%)"></div>`;

/**
 * 끝이 둥근 고리(시계 방향 320°)와 재생 버튼.
 *
 * [mono]가 true면 Android 테마 아이콘용으로 모두 흰색이며 빛 번짐 없음.
 */
function halo({ scale = 1, mono = false } = {}) {
  const ring = mono
    ? '#FFFFFF'
    : `conic-gradient(from 0deg, ${C.mint} 0deg, ${C.purple} 170deg, ${C.pink} 320deg, ${C.pink} 360deg)`;
  const ringStyle = `background:${ring};`;
  return `
  <div class="layer" style="transform:scale(${scale})">
    ${mono ? '' : `<div class="ring glow" style="${ringStyle}"></div>`}
    <div class="ring" style="${ringStyle}"></div>
    <div class="cap" style="left:465px;top:211px;background:${mono ? '#FFFFFF' : C.mint}"></div>
    <div class="cap" style="left:302px;top:271px;background:${mono ? '#FFFFFF' : C.pink}"></div>
    <svg viewBox="0 0 ${SIZE} ${SIZE}" style="${mono ? '' : 'filter:drop-shadow(0 0 40px rgba(157,95,255,.55))'}">
      <polygon points="470,440 470,584 590,512" fill="#FFFFFF" stroke="#FFFFFF"
        stroke-width="56" stroke-linejoin="round"/>
    </svg>
  </div>`;
}

const page = (body) => `<!doctype html><html><head><meta charset="utf-8"><style>
  html,body{margin:0;width:${SIZE}px;height:${SIZE}px;overflow:hidden;background:transparent}
  .layer,svg{position:absolute;inset:0}
  .ring{position:absolute;left:212px;top:212px;width:600px;height:600px;border-radius:50%;
    -webkit-mask:radial-gradient(circle, transparent 0 206px, #000 208px),
      conic-gradient(#000 0 320deg, transparent 320deg);
    -webkit-mask-composite:source-in;mask-composite:intersect}
  .glow{filter:blur(70px);opacity:.7}
  .cap{position:absolute;width:94px;height:94px;border-radius:50%}
</style></head><body>${body}</body></html>`;

const ICONS = {
  // iOS·구형 Android용 전체 아이콘.
  icon: page(BACKGROUND + halo()),
  background: page(BACKGROUND),
  foreground: page(halo({ scale: ADAPTIVE_SCALE })),
  // Android 13 테마 아이콘. 투명도만 사용됨.
  monochrome: page(halo({ scale: ADAPTIVE_SCALE, mono: true })),
};

mkdirSync(OUT_DIR, { recursive: true });
const work = mkdtempSync(join(tmpdir(), 'tunestash-icon-'));
try {
  for (const [name, html] of Object.entries(ICONS)) {
    const htmlPath = join(work, `${name}.html`);
    const pngPath = resolve(OUT_DIR, `${name}.png`);
    writeFileSync(htmlPath, html);
    execFileSync(CHROME, [
      '--headless=new',
      '--disable-gpu',
      '--hide-scrollbars',
      '--default-background-color=00000000',
      `--window-size=${SIZE},${SIZE}`,
      `--screenshot=${pngPath}`,
      pathToFileURL(htmlPath).href,
    ], { stdio: 'ignore' });

    const png = readFileSync(pngPath);
    const width = png.readUInt32BE(16);
    const height = png.readUInt32BE(20);
    if (width !== SIZE || height !== SIZE) {
      throw new Error(`${name}.png is ${width}x${height}, expected ${SIZE}x${SIZE}`);
    }
    console.log(`${name}.png ${width}x${height} ${png.length} bytes`);
  }
} finally {
  rmSync(work, { recursive: true, force: true });
}
