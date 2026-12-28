// Puts the captions from design/store-listing-languages.md on real app screens, in the size the App Store asks for.
// Usage: node scripts/store-pictures.mjs <folder with one folder of screens per language> <folder for the results>
// Needs Playwright, and fonts for Japanese, Korean and Chinese on this computer.
import { createRequire } from 'node:module'
import { existsSync, mkdirSync, readFileSync, readdirSync } from 'node:fs'
import { join, resolve } from 'node:path'
import { pathToFileURL } from 'node:url'
const { chromium } = createRequire(import.meta.url)('playwright')

const [from, to] = process.argv.slice(2).map(p => resolve(p))
const root = resolve(import.meta.dirname, '..')
const WIDTH = 1320, HEIGHT = 2868

const rows = readFileSync(join(root, 'design/store-listing-languages.md'), 'utf8')
  .split('## Screenshot captions')[1].split('\n## ')[0].split('\n')
  .filter(l => l.startsWith('| ')).slice(1).map(l => l.split('|').slice(2, 8).map(c => c.trim()))
const languages = ['en', 'es-MX', 'pt-BR', 'ja', 'de', 'fr', 'es', 'it', 'ko', 'ar', 'zh-Hant']
if (rows.length !== languages.length) throw new Error('One caption row per language is needed')

// screen: the app screen. photo: the screen whose finished photo lies on top, as a print.
const pictures = [
  { name: '1-result', screen: 'camera', photo: 'result', back: '#1B3BFF', ink: '#FFFFFF', key: '#FFB21A' },
  { name: '2-camera', screen: 'match', back: '#FFB21A', ink: '#0B0F2E', key: '#0B0F2E' },
  { name: '3-swap', screen: 'swap', photo: 'first', back: '#00704F', ink: '#FFFFFF', key: '#FFB21A' },
  { name: '4-own', screen: 'own', back: '#6D0F33', ink: '#FFFFFF', key: '#FFC4BB' },
  { name: '5-poses', screen: 'list', back: '#FFC4BB', ink: '#0B0F2E', key: '#1B3BFF' },
  { name: '6-new', screen: 'new', back: '#CDBBFF', ink: '#0B0F2E', key: '#6D0F33' },
]
const file = p => pathToFileURL(p).href
const other = { ja: '"Hiragino Sans","Noto Sans CJK JP"', ko: '"Apple SD Gothic Neo","Noto Sans CJK KR"', 'zh-Hant': '"PingFang TC","Noto Sans CJK TC"', ar: 'Alexandria' }

const browser = await chromium.launch({ args: ['--allow-file-access-from-files'] })
const page = await browser.newPage({ viewport: { width: WIDTH, height: HEIGHT } })
let made = 0
for (const lang of readdirSync(from).filter(l => languages.includes(l))) {
  mkdirSync(join(to, lang), { recursive: true })
  for (const [i, p] of pictures.entries()) {
    const screen = join(from, lang, p.screen + '.png'), photo = p.photo && join(from, lang, p.photo + '.png')
    if (!existsSync(screen) || (photo && !existsSync(photo))) { console.log(`left out: ${lang} ${p.name}`); continue }
    const caption = rows[languages.indexOf(lang)][i].replace(/\s*\*\*(.+?)\*\*[,、，،]?\s*/, (_, w) => `<b>${w}</b>`)
    await page.goto(file(join(root, 'design/store-listing.md')))
    await page.setContent(`<html lang="${lang}" dir="${lang === 'ar' ? 'rtl' : 'ltr'}"><style>
      @font-face { font-family: Archivo; font-weight: 800; src: url("${file(join(root, 'App/Resources/Fonts/PSArchivo-ExtraBold.ttf'))}") }
      @font-face { font-family: Alexandria; font-weight: 800; src: url("${file(join(root, 'Translations/Fonts/Alexandria-ExtraBold.ttf'))}") }
      * { margin: 0; box-sizing: border-box }
      body { width: ${WIDTH}px; height: ${HEIGHT}px; overflow: hidden; background: ${p.back}; color: ${p.ink}; position: relative;
        font: 800 92px/${lang === 'ar' ? 1.3 : 1.12} ${other[lang] ?? 'Archivo'}; letter-spacing: ${lang === 'ar' ? 0 : '-0.02em'} }
      h1 { font: inherit; position: absolute; left: 84px; right: 84px; top: 96px; height: 420px; display: flex; flex-direction: column; justify-content: center; word-break: keep-all }
      b { display: block; width: max-content; font-size: 190px; line-height: ${lang === 'ar' ? 1.36 : 1.08}; color: ${p.key} }
      .screen { position: absolute; left: 110px; top: 600px; width: 1100px; border-radius: 96px; display: block }
      /* In Arabic the pose's name sits at the right, so the print goes to the left. */
      .photo { position: absolute; ${lang === 'ar' ? 'left' : 'right'}: 48px; top: 1880px; width: 500px; border: 20px solid #fff; transform: rotate(${lang === 'ar' ? -4 : 4}deg) }
    </style><h1>${caption}</h1><img class="screen" src="${file(screen)}">${photo ? `<canvas class="photo"></canvas>` : ''}</html>`)
    await page.evaluate(async photo => {
      await Promise.all(['Archivo', 'Alexandria'].map(f => document.fonts.load(`800 90px ${f}`, 'Aع'))); await document.fonts.ready
      await Promise.all([...document.images].map(i => i.decode()))
      const h1 = document.querySelector('h1'), key = h1.querySelector('b')
      for (let s = 190; (key.offsetWidth > h1.clientWidth || h1.scrollHeight > h1.clientHeight) && s > 60; s -= 2) key.style.fontSize = s + 'px'
      for (let s = 92; h1.scrollHeight > h1.clientHeight && s > 50; s -= 2) h1.style.fontSize = s + 'px'
      if (key.offsetWidth > h1.clientWidth || h1.scrollHeight > h1.clientHeight) throw new Error('The caption does not fit')
      if (!photo) return
      // The photo on the result screen is the block that differs from the green around it.
      const img = new Image(); img.src = photo; await img.decode()
      const all = document.createElement('canvas'); all.width = img.width; all.height = img.height
      const c = all.getContext('2d', { willReadFrequently: true }); c.drawImage(img, 0, 0)
      const green = ([r, g, b]) => Math.abs(r - 0) < 12 && Math.abs(g - 112) < 12 && Math.abs(b - 79) < 12
      const at = (x, y) => c.getImageData(Math.round(x), Math.round(y), 1, 1).data
      const mid = img.width / 2, look = img.height * 0.3
      let l = mid, r = mid, t = look, b = look
      while (l > 0 && !green(at(l - 1, look))) l--
      while (r < img.width && !green(at(r, look))) r++
      const side = l + 6
      while (t > 0 && !green(at(side, t - 1))) t--
      while (b < img.height && !green(at(side, b))) b++
      const out = document.querySelector('canvas'); out.width = r - l; out.height = b - t
      out.getContext('2d').drawImage(all, l, t, r - l, b - t, 0, 0, r - l, b - t)
      if (Math.abs((b - t) / (r - l) - 4 / 3) > 0.05) throw new Error('The photo was not found on the result screen')
    }, photo && file(photo))
    await page.screenshot({ path: join(to, lang, p.name + '.jpg'), type: 'jpeg', quality: 92 })
    made++
  }
}
await browser.close()
console.log(`${made} pictures in ${to}`)
