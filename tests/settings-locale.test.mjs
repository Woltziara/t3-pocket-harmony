import test from 'node:test'
import assert from 'node:assert/strict'
import { appLocales,languageLabels,languageLabel,supportedLocale } from '../entry/src/main/ets/SettingsLocale.ts'

test('language selection follows region tags and exposes native names for all catalog languages', () => {
  assert.equal(supportedLocale('zh-Hans-CN'),'zh')
  assert.equal(supportedLocale('PT_br'),'pt-BR')
  assert.equal(supportedLocale('en-GB'),'en')
  assert.equal(supportedLocale('system'),'system')
  assert.equal(supportedLocale('unknown'),'en')
  assert.equal(languageLabels.length,appLocales.length)
  assert.equal(new Set(appLocales).size,11)
  for (const language of appLocales) {
    assert.equal(supportedLocale(language),language)
    for (const key of ['','general/language','nav-chat','search','system','new-thread','environments/status']) {
      assert.ok(languageLabel(language,key,''))
    }
    assert.equal(languageLabel(language,'unknown','本地项目'),'本地项目')
  }
})

test('connection diagnostics and linked environments have different translation ids', () => {
  assert.equal(languageLabel('en','environments/status',''),'Connection diagnostics')
  assert.equal(languageLabel('en','environments/linked',''),'Linked environments')
  assert.equal(languageLabel('es','general/language',''),'Idioma')
})

test('Chinese navigation and task controls retain the stable simulator text',()=>{
  assert.equal(languageLabel('zh','reset-tabs',''),'重置导航标签')
  assert.equal(languageLabel('zh','new-thread',''),'新会话')
  assert.equal(languageLabel('zh','nav-issues',''),'问题')
  assert.equal(languageLabel('zh','nav-pr',''),'PR')
})

import {settingsEntries} from '../entry/src/main/ets/SettingsIndex.ts'

test('all registered page headers have a localized catalog entry for every offered locale',()=>{
  for (const entry of settingsEntries) {
    for (const locale of appLocales) assert.ok(languageLabel(locale,entry.path,''),locale+' '+entry.path)
  }
})
