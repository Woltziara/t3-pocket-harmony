// Compare the ordinary single-column, visible user text branch only.
import {readFileSync} from 'node:fs'
import {join} from 'node:path'
import {execFileSync} from 'node:child_process'
import {createRequire} from 'node:module'

const sdk=process.env.DEVECO_HOME || '/Applications/DevEco-Studio.app/Contents'
const ts=createRequire(import.meta.url)(join(sdk,'sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript'))
const read=(root,path)=>readFileSync(join(root,path),'utf8')
function one(items,label){
  if(items.length!==1) throw Error(label+': expected one match, found '+items.length)
  return items[0]
}
function parse(name,source){
  const file=ts.createSourceFile(name,source,ts.ScriptTarget.Latest,true)
  if(file.parseDiagnostics.length) throw Error(name+' parse failed')
  return file
}
function nodes(root,predicate){
  const result=[]
  function visit(n){
    if(predicate(n)) result.push(n)
    ts.forEachChild(n,visit)
  }
  visit(root)
  return result
}
const flat=n=>n.getText().replace(/\s/g,'')
function variable(root,key){
  return one(nodes(root,n=>ts.isVariableDeclaration(n)&&flat(n.name)===key),key).initializer
}
function property(obj,key){
  return one(obj.properties.filter(p=>p.name && flat(p.name)===key),key).initializer
}
function value(node,env={}){
  if(ts.isParenthesizedExpression(node))return value(node.expression,env)
  if(ts.isNumericLiteral(node))return Number(node.text)
  if(ts.isStringLiteral(node))return node.text
  if(Object.hasOwn(env,flat(node)))return env[flat(node)]
  if(ts.isConditionalExpression(node))return value(value(node.condition,env)?node.whenTrue:node.whenFalse,env)
  if(ts.isBinaryExpression(node)){
    const a=value(node.left,env), b=value(node.right,env)
    switch(node.operatorToken.getText()){
      case '*':return a*b
      case '-':return a-b
      case '||':return a||b
      case '===':return a===b
    }
  }
  if(ts.isPrefixUnaryExpression(node)&&node.operator===ts.SyntaxKind.ExclamationToken)return !value(node.operand,env)
  if(node.kind===ts.SyntaxKind.NullKeyword)return null
  if(ts.isObjectLiteralExpression(node))return Object.fromEntries(node.properties.map(p=>[flat(p.name),value(p.initializer,env)]))
  throw Error('unsupported expression '+flat(node))
}
function android(feed,fold){
  const f=parse('ThreadFeed.tsx',feed)
  const body=one(nodes(f,n=>ts.isJsxOpeningElement(n)&&flat(n.tagName)==='CollapsibleUserMessageBody'),'body')
  const attr=(n,key)=>one(n.attributes.properties.filter(p=>p.name&&flat(p.name)===key),key).initializer.expression
  let parent=body.parent.parent
  while(parent && !(ts.isJsxElement(parent)&&flat(parent.openingElement.tagName)==='View' &&
    parent.openingElement.attributes.properties.some(p=>p.name && flat(p.name)==='style')))parent=parent.parent
  const style=attr(parent.openingElement,'style')
  const ratio=value(variable(f,'userBubbleMaxWidth'),{contentWidth:100})
  const env={'props.duoColumns':false,'props.userBubbleMaxWidth':ratio,bubbleBodyVisible:true,
    hasReviewCommentContext:false,hasWideBlock:false,foldExpanded:false}
  const cap=value(property(style,'maxWidth'),env)
  const override=value(one(style.properties.filter(ts.isSpreadAssignment),'width override').expression,env)
  const pad=value(variable(f,'USER_BUBBLE_HORIZONTAL_PADDING'))
  const inner=value(variable(f,'bubbleContentMaxWidth'),{...env,USER_BUBBLE_HORIZONTAL_PADDING:pad})
  const available=value(attr(body,'availableWidth'),{bubbleContentMaxWidth:inner})
  const t=parse('Body.tsx',fold)
  const clip=one(nodes(t,n=>ts.isPropertyAssignment(n)&&flat(n.name)==='maxHeight'),'fold clip')
  if(flat(clip.initializer)!=='FOLDED_HEIGHT')throw Error('fold clip disconnected')
  const height=value(variable(t,'FOLDED_HEIGHT'))
  const threshold=variable(t,'isTallEnoughToFold').body
  if(!flat(threshold).startsWith('height>='))throw Error('fold comparison changed')
  let wrapper=parent.parent
  while(wrapper && !ts.isJsxElement(wrapper))wrapper=wrapper.parent
  if(!ts.isJsxElement(wrapper))throw Error('unknown bubble wrapper')
  const copy=one(nodes(wrapper,n=>ts.isJsxSelfClosingElement(n)&&flat(n.tagName)==='UserMessageCopyButton'),'copy')
  const copyButton=one(nodes(one(nodes(f,n=>ts.isFunctionDeclaration(n)&&n.name?.text==='UserMessageCopyButton'),'copy implementation'),
    n=>ts.isJsxSelfClosingElement(n)&&flat(n.tagName)==='CopyTextButton'),'copy control')
  const bottom=one([...parent.getText().matchAll(/px-3\.5 pb-([\d.]+)/g)],'body inset')
  const footer=one([...wrapper.getText().matchAll(/className="mt-([\d.]+) flex-row items-center justify-end gap-1 pr-0.5"/g)],'footer')
  const unit=pad/3.5
  const outside=copy.getStart()>parent.end
  return {widthPercent:override?.width??cap,widthMode:override?.width?'fixed':'max',
    footerOutside:outside,bottomInset:Number(bottom[1])*unit,footerGap:Number(footer[1])*unit,
    copySize:value(attr(copyButton,'buttonSize')),iconSize:value(attr(copyButton,'iconSize')),
    horizontalInset:pad,explicitBodyWidth:available===cap-2*pad,
    foldHeight:height,foldAt:value(threshold.right,{FOLDED_HEIGHT:height})}
}

// Parse ArkUI modifier chains as TypeScript expressions, not the declarative UI blocks.
function method(src,name){
  return one([...src.matchAll(new RegExp('^  '+name+'\\([^\\n]*\\)[^{\\n]*\\{\\n([\\s\\S]*?)^  \\}$','gm'))],name)[1]
}
function harmony(src,wire){
  const bubble=method(src,'bubble')
  const suffix=one([...bubble.matchAll(/^    \}(\.alignItems[^\n]*\n      \.padding[^\n]*)/gm)],'bubble modifiers')[1]
  const attrs=parse('mods.ts','bubble'+suffix)
  const calls=nodes(attrs,n=>ts.isCallExpression(n)&&ts.isPropertyAccessExpression(n.expression))
  const arg=key=>one(calls.filter(n=>flat(n.expression.name)===key),key).arguments[0]
  const env={'m.type':'user_message'}
  const fixed=calls.some(n=>flat(n.expression.name)==='width')
  const percent=value(fixed?arg('width'):property(arg('constraintSize'),'maxWidth'),env)
  if(!/^\d+(\.\d+)?%$/.test(percent))throw Error('width unit')
  const padding=value(arg('padding'),env)
  if(padding.left!==padding.right)throw Error('asymmetric bubble padding')
  const row=method(src,'messageRow')
  if(!src.includes('Row() { this.messageRow(m) }'))throw Error('message row disconnected')
  const inBubble=bubble.includes("if (m.type === 'user_message' && messageTime(m))")
  const control=inBubble?bubble:row
  const button=one([...control.matchAll(/Button\('⧉'\)\.height\((\d+)\)\.width\((\d+)\)[^\n]*?\.fontSize\((\d+)\)/g)],'copy button')
  if(button[1]!==button[2])throw Error('nonsquare control')
  const gap=one([...row.matchAll(/Column\(\{\s*space:\s*([\d.]+)\s*\}\)\s*\{\s*this\.bubble\(m\)/g)],'user footer gap')
  const outside=!inBubble&&row.indexOf('this.bubble(m)')<row.indexOf('Text(messageTime(m))') &&
    row.includes(".id('user-message-footer')")&&row.includes('this.copyCode(m.text')
  const markdown=method(src,'markdownBlock')
  const span=one([...markdown.matchAll(/^\s*this\.renderSpans\(part\.spans,.*\n\s*\}([\s\S]*?)\.copyOption\(/gm)],'text modifiers')[1]
  const text=parse('text.ts','text'+span)
  const widths=nodes(text,n=>ts.isCallExpression(n)&&ts.isPropertyAccessExpression(n.expression)&&['width','constraintSize'].includes(flat(n.expression.name)))
  if(widths.length>1)throw Error('ambiguous paragraph width')
  const body=method(src,'formattedMessage')
  if(!body.includes('this.markdownBlock(group)')||!/\}\.(width\('100%'\)|constraintSize\(\{maxWidth:'100%'\}\))/.test(body)||
    !method(src,'sentMessage').includes('this.formattedMessage(m)')||!bubble.includes('this.sentMessage(m)'))throw Error('message path changed')
  if(!method(src,'sentMessage').includes(': USER_FOLD_HEIGHT})')||
    !method(src,'measureUserMessage').includes('canFoldBody(height)'))throw Error('fold path changed')
  const t=parse('wire.ts',wire)
  const height=value(variable(t,'USER_FOLD_HEIGHT'))
  const fn=one(nodes(t,n=>ts.isFunctionDeclaration(n)&&n.name?.text==='canFoldBody'),'fold function')
  const compare=one(nodes(fn,n=>ts.isBinaryExpression(n)&&flat(n.left)==='height'&&n.operatorToken.kind===ts.SyntaxKind.GreaterThanEqualsToken),'fold comparison')
  return {widthPercent:parseFloat(percent),widthMode:fixed?'fixed':'max',horizontalInset:padding.left,
    footerOutside:outside,bottomInset:padding.bottom,footerGap:Number(gap[1]),copySize:Number(button[1]),iconSize:Number(button[3]),
    explicitBodyWidth:widths.length===1&&value(flat(widths[0].expression.name)==='width'?widths[0].arguments[0]:property(widths[0].arguments[0],'maxWidth'))==='100%',
    foldHeight:height,foldAt:value(compare.right,{USER_FOLD_HEIGHT:height})}
}
function main(){
  const [up,root='.']=process.argv.slice(2)
  if(!up)throw Error('Pass the pinned Android checkout')
  const base='apps/mobile/src/features/threads/'
  const ref='18152825ca2c992d550a70f1820138b0bb88add2'
  const original=file=>execFileSync('git',['-C',up,'show',ref+':'+base+file+'.tsx'],{encoding:'utf8'})
  const a=android(original('ThreadFeed'),original('CollapsibleUserMessageBody'))
  const h=harmony(read(root,'entry/src/main/ets/pages/Index.ets'),read(root,'entry/src/main/ets/Wire.ts'))
  console.log('ordinary user text | Android | Harmony | source values (not physical pixels)')
  for(const k of Object.keys(a)){
    const same=a[k]===h[k]
    console.log(k,a[k],h[k],same?'MATCH':'DIFF')
    if(!same)process.exitCode=1
  }
}
try{main()}catch(e){console.error('UNVERIFIED',e.message);process.exitCode=2}
