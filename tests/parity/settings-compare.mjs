// Trusted local sources only. Check the language picker, system fallback and usage windows.
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { stripTypeScriptTypes } from 'node:module'
import { spawnSync } from 'node:child_process'
import { isDeepStrictEqual } from 'node:util'
import assert from 'node:assert/strict'

function compare(android, harmony) {
  const mobile = join(android, 'apps/mobile')
  const ets = join(harmony, 'entry/src/main/ets')
  const read = (...parts) => readFileSync(join(...parts), 'utf8')
  const config = JSON.parse(read(mobile, 'gt.config.json'))
  const locales = [config.defaultLocale, ...config.locales]
  const route = read(mobile, 'src/features/settings/SettingsLanguageRouteScreen.tsx')
  const panel = read(ets, 'pages/SettingsPanel.ets')
  assert(route.includes('...SUPPORTED_LOCALES.map((locale) => ({ language: locale, label: nativeLanguageName(locale) }))'))
  assert(panel.includes('ForEach(appLocales,') && panel.includes('this.option(languageLabels[index],'))
  const compile = (src, names) => Function(stripTypeScriptTypes(src.replace(/^export /gm, '')) +
    '\nreturn {' + names + '}')()
  const ref = compile(read(android, 'packages/client-runtime/src/locales.ts'), 'nativeLanguageName,resolveLocale')
  const app = compile(read(ets, 'SettingsLocale.ts'), 'appLocales,languageLabels,supportedLocale')
  let failed = false
  function check(name, expected, actual) {
    const ok = isDeepStrictEqual(expected, actual)
    if (!ok) failed = true
    console.log(JSON.stringify({case:name, expected, actual, ok}))
  }
  check('language picker', locales.map(code => [code, ref.nativeLanguageName(code)]),
    app.appLocales.map((code, index) => [code, app.languageLabels[index]]))
  for (const tag of [...locales, 'zh-Hans-CN', 'zh-Hant-TW', 'zh_HK', 'PT_br', 'pt-BR-u-nu-latn', 'pt-PT', 'unknown']) {
    check(tag, ref.resolveLocale('system', [tag], locales, config.defaultLocale), app.supportedLocale(tag))
  }
  const usage = spawnSync(process.execPath, [join(import.meta.dirname, 'usage.mjs'), android, harmony],
    {encoding:'utf8'})
  process.stdout.write(usage.stdout)
  if (usage.status === 1 && usage.stdout.includes('PARITY_DIFFERENCE')) failed = true
  else if (usage.status !== 0) throw Error(usage.stderr || 'Usage probe unavailable')
  if (failed) console.log('PARITY_DIFFERENCE')
  return Number(failed)
}
try {
  process.exitCode = compare(...process.argv.slice(2))
} catch (error) {
  console.error(error.message)
  process.exitCode = 2
}
