import test from 'node:test'
import assert from 'node:assert/strict'
import { documentTarget, inlineParts, isMarkdownPreviewFile, markdownInline, mediaKind } from '../entry/src/main/ets/Markdown.ts'

const at = href => documentTarget('/fixture/work','docs/guide/index.md',href)

test('local sources are relative to the document, not the project list',()=>{
  assert.equal(at('photo.png').path,'docs/guide/photo.png')
  assert.equal(at('../photo%20%281%29.png?rev=2#preview').path,'docs/photo (1).png')
  assert.equal(at('../../intro.md').path,'intro.md')
  assert.equal(at('/fixture/work/docs/intro.md').path,'docs/intro.md')
  assert.equal(at('#标题').path,'docs/guide/index.md')
  assert.equal(at('other.md#install').anchor,'install')
  assert.equal(at('code.ts:22:8').line,22)
  assert.equal(at('code.ts#L27-L31').line,27)
  assert.equal(documentTarget('/fixture/work','','src/app.ts').path,'src/app.ts')
})

test('unreadable targets never become Studio or device reads',()=>{
  for(const link of ['../../../private','/%2e%2e/keys','/fixture/work2/other','file:///etc/data',
    '//offsite/a','%2F%2Fremote/x','bad%zz','../%00name', 'data:text/html,foo','javascript:alert(1)',
    '..\\..\\..\\private','../../%2e%2e/x','%2Ffixture%2Fwork%2F..%2Fother','https://user@evil.test/x']){
    assert.equal(at(link),undefined,link)
  }
})

test('embeds stay ordered, title and alt are separate, video links retain media type',()=>{
  const parts = inlineParts('A ![plot](<a b.png> "Title") B [clip](../demo.MP4#t=4) C')
  assert.deepEqual(parts.map(p=>p.media?.text || p.spans[0].text),['A ','plot',' B ','clip',' C'])
  assert.equal(parts[1].media.url,'a b.png')
  assert.equal(at(parts[3].media.url).kind,'video')
  assert.equal(markdownInline('![](icon.svg)')[0].kind,'embed')
  assert.equal(markdownInline('[clip](demo(1).mov)')[0].url,'demo(1).mov')
  assert.equal(inlineParts('`![x](photo.png)`')[0].spans[0].kind,'code')
  assert.equal(mediaKind('https://example.com/a.WEBP?v=1'),'image')
  assert.equal(at('https://example.com/data?q=1').kind,'web')
  assert.equal(isMarkdownPreviewFile('draft.xml'),false)
})

test('HTTPS embeds use the authored URL even without a filename, ordinary links stay links',()=>{
  for(const href of ['https://example.com/photo?size=120#illustration','https://cdn.example.test/a.png?v=1','HTTPS://example.org/path']){
    const embedded=documentTarget('','',href,true)
    assert.equal(embedded.kind,'image')
    assert.equal(embedded.path,href)
  }
  assert.equal(documentTarget('','','https://example.com/image').kind,'web')
  assert.equal(documentTarget('','','https://example.com/movie.mp4',true).kind,'video')
  for(const href of ['http://example.com/image','https://invalid..host/image','https://example.org:72000/img','https://user@host/img']) {
    assert.equal(documentTarget('/work','doc.md',href,true),undefined)
  }
})
