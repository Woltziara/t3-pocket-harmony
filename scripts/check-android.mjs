// Run with Node 24+ and an upstream source checkout. No phone, login or server data needed.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createHash } from 'node:crypto'
import { stripTypeScriptTypes } from 'node:module'
import { join } from 'node:path'
import { runInNewContext } from 'node:vm'
import * as tree from '../entry/src/main/ets/FileTree.ts'
import { documentTarget, mediaKind, imageFrame, isMarkdownPreviewFile } from '../entry/src/main/ets/Markdown.ts'
import * as fold from '../entry/src/main/ets/FoldLayout.ts'
import * as wire from '../entry/src/main/ets/Wire.ts'

const revision = '18152825ca2c992d550a70f1820138b0bb88add2'
const sources = {
  "video.ts": ["packages/shared/src/video.ts", "dd2436a54c14990108fd121e57b7d7e81b7598c1"],
  "path.ts": ["packages/shared/src/path.ts", "4e2dc7f83fde0ffe944347093cbafa0576b15f60"],
  "mediaPreview.ts": ["packages/shared/src/mediaPreview.ts", "32809c36a287ca0ee3bed2d518c6f67a798a615c"],
  "fileLinks.ts": ["packages/shared/src/fileLinks.ts", "237bcfb12c97adda8e4a240dcb2ee0c2b900f95f"],
  "markdownImageSize.ts": ["apps/mobile/src/features/threads/markdownImageSize.ts", "c01f85ca464ea7101f510227217c4a65e1c7dce2"],
  "filePath.ts": ["apps/mobile/src/features/files/filePath.ts", "939016145b07cbe24f602cfbaa4601c7cc03c1ae"],
  "navigation-tab-order.ts": ["apps/mobile/src/features/layout/workspace/navigation-tab-order.ts", "955b398413fc22b3b7ce8673eed0c51977091d68"],
  "fileTree.ts": ["apps/mobile/src/features/files/fileTree.ts", "d9be86cb6d98ce1329c464ea124ae2e7d2d033c9"],
  "threadGroups.ts": [
    "packages/client-runtime/src/state/threadGroups.ts",
    "50c8d87f6eef5240692b434bbebb0861e6f7e08f"
  ],
  "threadList.ts": [
    "packages/client-runtime/src/state/threadList.ts",
    "af1a607d1f4fcbf42e983688f43b44d9a6def7c4"
  ],
  "threadSort.ts": [
    "packages/client-runtime/src/state/threadSort.ts",
    "bbe85f86d4a3833e3e08809a335fd277e6a302bf"
  ],
  "pinOrderKey.ts": [
    "packages/shared/src/pinOrderKey.ts",
    "1f51f3418d0ae9cc992b72e9b8ff0898ecfffdf3"
  ],
  "layout.ts": [
    "apps/mobile/src/lib/layout.ts",
    "e4744aabe33d0337eee8c395632c6513540e1e09"
  ],
  "AndroidWorkspaceNavigation.android.tsx": [
    "apps/mobile/src/features/layout/workspace/AndroidWorkspaceNavigation.android.tsx",
    "0792cd3e1556d133dfeec44392f63a045cc07454"
  ],
  "useFileTreeEntries.ts": [
    "apps/mobile/src/features/files/useFileTreeEntries.ts",
    "0d626a56cf9895f91fe92d398c925b4d698069a0"
  ]
}
const base = process.argv[2]
function original(name) {
  const [path,sha] = sources[name]
  const bytes = readFileSync(base ? join(base,path) : join('.local','up-'+name))
  const actual = createHash('sha1').update('blob '+bytes.length+'\0').update(bytes).digest('hex')
  assert.equal(actual,sha,'Unexpected upstream source: '+path)
  return bytes.toString()
}

// Include only the source's pure functions. Native imports and UI initialization never run.
function declarations(src, names) {
  const blocks = src.split(/(?=^(?:export )?(?:function |const |type |interface |class |import ))/m)
  return names.map(name => {
    const block = blocks.find(b=>new RegExp('^(?:export )?(?:const|function) '+name+'\\b').test(b))
    assert.ok(block,'Missing upstream definition '+name)
    return block.replace(/^export /,'')
  }).join('\n')
}
const list = original('threadList.ts')
const sort = original('threadSort.ts')
const groups = original('threadGroups.ts')
const layout = original('layout.ts')
const android = original('AndroidWorkspaceNavigation.android.tsx')
const section = list.match(/export function (\w+ThreadListSection)\(/)[1]
const groupOrder = groups.match(/export function (\w+GroupMembers)</)[1]
const lift = groups.match(/export function (\w+PinnedGroups)</)[1]
const collapsed = groups.match(/export function (threadGroupCollapsed)\(/)[1]
const toggle = groups.match(/export function (toggleThreadGroupCollapse)\(/)[1]
const sortNames = [...sort.matchAll(/^(?:export )?(?:function|const) (\w+)/gm)].map(m=>m[1])
const sortFns = sortNames.filter(n=>/^(toSortableTimestamp|activeThreadAnchorTimestampMs|sortPinnedThreadsByOrderKey|groupMemberKeys|IMPLIED_KEY_WIDTH|IMPLIED_KEY_MAX_MS|activeThreadSortKey|activeOrderKeyAt|ACTIVE_ORDER|activeSortKeys|sortActiveThreadsByOrderKey)$/.test(n))
const layoutFns = [...layout.matchAll(/^(?:export )?(?:const|function) (\w+)/gm)].map(m=>m[1])
  .filter(n=>/^(clamp|alignListPaneToHinge|deriveLayout|deriveWorkspacePaneLayout|deriveFileInspectorPaneLayout|constrainAuxiliaryPaneWidth|[A-Z_]+_(WIDTH|HEIGHT))$/.test(n))
const code = [
  declarations(original('navigation-tab-order.ts'),['SHARED_SLOT_TABS','isSharedSlotTab','sharedSlotAbsentee']),
  declarations(original('markdownImageSize.ts'),['MARKDOWN_IMAGE_MAX_WIDTH','MARKDOWN_IMAGE_MAX_HEIGHT','resolveMarkdownImageDisplaySize']),
  declarations(original('path.ts'),['isNetworkPath','isHostPath','isUncPath','isWindowsDrivePath','isWindowsAbsolutePath','isAbsolutePath']),
  declarations(original('fileLinks.ts'),['joinPath','stripLeadingCurrentDir','LEADING_POSIX_CURRENT_DIR_PATTERN',
    'LEADING_WINDOWS_CURRENT_DIR_PATTERN','LINK_BASE_ROOT_PATTERN','resolveMarkdownLinkPath',
    'POSITION_SUFFIX_CAPTURE_PATTERN','POSITION_HASH_PATTERN','splitFilePathPosition']),
  declarations(original('filePath.ts'),['isMarkdownPreviewFile','normalizeRelativePath','resolveFileLinkPath',
    'resolveMarkdownFileLinkPath','resolveWorkspaceRelativeFilePath']),
  declarations(original('video.ts'),['VIDEO_MIME_TYPE_BY_EXTENSION','isAsxPlaylistName','isGoModuleFile','videoMimeType']),
  declarations(original('mediaPreview.ts'),['IMAGE_MIME_TYPE_BY_EXTENSION','AUDIO_MIME_TYPE_BY_EXTENSION',
    'audioMimeTypeFromExtension','mediaMimeTypeFromExtension','mediaMimeType','mediaKindFromPath']),
  declarations(original('fileTree.ts'),['createMutableNode','freezeNode','fileNameCollator','compareNodes',
    'buildFileTree','flattenNode','flattenFileTree']),
  declarations(layout,layoutFns),
  declarations(android,['ANDROID_WORKSPACE_RAIL_WIDTH']),
  declarations(original('pinOrderKey.ts'),['LEADING_ORDER_TIER']),
  declarations(sort,sortFns),
  declarations(groups,['threadGroups',groupOrder,lift,'threadGroupStartsCollapsed','threadGroupCollapseKey',
    collapsed,'MAX_TOGGLED_THREAD_GROUPS',toggle]),
  declarations(list,[section]),
  '({resolveMarkdownFileLinkPath,resolveWorkspaceRelativeFilePath,splitFilePathPosition,mediaKindFromPath,'+
    'VIDEO_MIME_TYPE_BY_EXTENSION,IMAGE_MIME_TYPE_BY_EXTENSION,resolveMarkdownImageDisplaySize,isMarkdownPreviewFile,alignListPaneToHinge,sharedSlotAbsentee,buildFileTree,flattenFileTree,deriveLayout,deriveWorkspacePaneLayout,ANDROID_WORKSPACE_RAIL_WIDTH,sortPinnedThreadsByOrderKey,'+
    'sortActiveThreadsByOrderKey,activeOrderKeyAt,'+[groupOrder,lift,collapsed,toggle,section].join(',')+'})'
].join('\n;\n')
const ref = runInNewContext(stripTypeScriptTypes(code),{URL}, {timeout:2000,codeGeneration:{strings:false,wasm:false}})
for (const last of ['issues','pullRequests',undefined]) {
  for (const hidden of [[],['issues'],['pullRequests']]) {
    const omitted = ref.sharedSlotAbsentee('threads',last,hidden)
    assert.equal(wire.projectSlot(last ?? '',!hidden.includes('pullRequests'),!hidden.includes('issues')),
      omitted === 'issues' ? 'pr' : 'issues')
  }
}
for (const path of ['README.md','guide/MANUAL.MDX','doc.markdown','notes.MDOWN','a.mkd','draft.xml','README.md.txt','README']) {
  assert.equal(isMarkdownPreviewFile(path),ref.isMarkdownPreviewFile(path),path)
}
let pathCases=0
const project='/fixtures/work'
for(const doc of ['notes.md','docs/chapter/intro.md','docs/guide.md','one/two/three/example.md']) {
  const directory=project+'/'+doc.split('/').slice(0,-1).join('/')
  for (const name of ['main.ts','cover.png','demo.mp4','目录/说明.md','notes 2.md','a(b).txt']) {
    for (const prefix of ['','./','../','../../','../../../','../src/./',project+'/']) {
      for(const marker of ['','#L8','#L9C4-L14',':27:3',':15–20']) {
        const loc=ref.splitFilePathPosition(prefix+name+marker.split('#')[0],marker.startsWith('#')?marker:'')
        const absolute=ref.resolveMarkdownFileLinkPath(project,directory,loc.path)
        const expected=ref.resolveWorkspaceRelativeFilePath(project,absolute)
        const actual=documentTarget(project,doc,prefix+encodeURI(name)+marker)
        assert.equal(actual?.path ?? null,expected,doc+' → '+prefix+name+marker)
        if(expected) assert.equal(actual.line,loc.line ?? 0)
        pathCases++
      }
    }
  }
}
let kindCases=0
for(const ext of [...ref.IMAGE_MIME_TYPE_BY_EXTENSION.keys(),...Array.from(ref.VIDEO_MIME_TYPE_BY_EXTENSION.keys(),n=>'.'+n),'.3gp','.md','.xml']) {
  for(const href of ['path/name'+ext,'../文件'+ext.toUpperCase()+'?rev=2#thumb','https://example.test/file%2E'+ext.slice(1)]) {
    assert.equal(mediaKind(href),ref.mediaKindFromPath(href) ?? '',href)
    kindCases++
  }
}
console.log('Android file targets:',pathCases,'image/video types:',kindCases)
let mediaCases=0
for (const sourceWidth of [0,1,80,480,1024,3184]) {
  for(const sourceHeight of [1,40,480,2232,4096]) {
    for (const availableWidth of [0,200,350,480,640,1008]) {
      const expected=ref.resolveMarkdownImageDisplaySize({sourceWidth,sourceHeight,availableWidth})
      assert.equal(JSON.stringify(imageFrame(sourceWidth,sourceHeight,availableWidth)),JSON.stringify(expected))
      mediaCases++
    }
  }
}
console.log('Android image sizing:',mediaCases)
let folds=0
for (const outer of [351,599,600,696,719,720,728,820,1024,1107.5,1480]) {
  for(const height of [599,600,776,1184]) {
    for (const [left,right] of [[0,0],[24,0],[0,18],[44,32]]) {
      const width=outer-left-right
      const layout=ref.deriveLayout({width,height})
      const leading=layout.usesSplitView ? ref.ANDROID_WORKSPACE_RAIL_WIDTH : 0
      for (const gap of [0,1,6.5,18]) {
        for (const x of [-1,351,352,353,width/2,width-320-gap,width-319-gap,width+1]) {
          const crease={x,y:0,width:gap,height}
          const expected=ref.alignListPaneToHinge({layout,hinge:crease,viewportWidth:width,leadingWidth:leading})
          const actual=fold.alignedSplit(width,height,leading,[crease])
          assert.equal(actual.list || layout.listPaneWidth,expected.listPaneWidth)
          assert.equal(actual.gap,expected.listPaneGap ?? 0)
          folds++
        }
      }
    }
  }
}
for(const [prior,angle,expected] of [[false,170,true],[false,171,false],[true,174,true],[true,175,false]]) {
  assert.equal(fold.bentAxis(prior,angle,false),expected)
}
for(const status of [1,2,3,11,12,13,21,22,23]) {
  const axes=fold.foldedAxes(status)
  assert.equal(fold.bentAxis(false,undefined,axes[0]),[3,13,23].includes(status))
  assert.equal(fold.bentAxis(false,undefined,axes[1]),[21,22,23].includes(status))
}
for (const used of [0,12,24,60]) {
  assert.equal(fold.remainingInset(24,used),Math.max(24-used,0))
}
assert.equal(fold.alignedSplit(1100,780,72,[{x:0,y:350,width:1100,height:12}]).list,0)
assert.equal(fold.alignedSplit(1100,780,72,[{x:400,y:0,width:0,height:780},{x:710,y:0,width:6,height:780}]).list,328)
for(const [status,target] of [[11,0],[13,2100],[21,0],[23,0]]) {
  const axes=fold.foldedAxes(status)
  const creases=[1008,2100].map(x=>({x:x/2.875,y:0,width:128/2.875,height:2232/2.875}))
    .filter((_,i)=>axes[fold.creaseAxis(i,2,0)])
  const split=fold.alignedSplit(3184/2.875,2232/2.875,72,creases)
  assert.equal(split.list ? Math.round((split.list+72)*2.875) : 0,target)
}
console.log('Android hinge comparisons:',folds)
let layouts=0
for(const height of [351,599,600,776,1107]) {
  for(const width of [351,599,600,610,690,719,720,727,819,820,940,1000,1107,1188,1400]) {
    const originalLayout = ref.deriveLayout({width,height})
    const mode = wire.workspaceLayout(width,height)
    assert.equal(({phone:'compact',drawer:'medium',split:'expanded'})[mode],originalLayout.variant)
    const usable = wire.workspaceWidth(width,mode!=='phone')
    assert.equal(usable,Math.max(0,width-(originalLayout.usesSplitView?ref.ANDROID_WORKSPACE_RAIL_WIDTH:0)))
    if (originalLayout.usesSplitView) assert.equal(wire.androidSidebarWidth(width),originalLayout.listPaneWidth)
    const panels = ref.deriveWorkspacePaneLayout({layout:originalLayout,viewportWidth:width,
      primarySidebarPreferredVisible:true,auxiliaryPanePreferredVisible:true})
    const panelWidth = wire.androidInspectorWidth(width,mode!=='phone')
    assert.equal(panelWidth,panels.auxiliaryPaneWidth ?? 0)
    if(panelWidth) assert.equal(wire.sidebarBesideInspector(width,wire.androidSidebarWidth(width),panelWidth),panels.primarySidebarVisible)
    layouts++
  }
}
for(const n of [0,1,1734672640999,26**10-1]) assert.equal(wire.activeOrderKeyAt(n),ref.activeOrderKeyAt(n))
let seed=37
function random(n){ seed=(Math.imul(seed,1664525)+1013904223)>>>0;return seed%n }
const iso=n=>new Date(1500000000000+n*1000).toISOString()
const now=Date.parse('2026-12-31')
const cases=300
for (let run=0;run<cases;run++) {
  const rows=Array.from({length:1+random(22)},(_,i)=>{
    const id='t'+i
    const g=random(5)
    const createdAt=iso(random(500))
    return {id,environmentId:'local',projectId:'p'+random(2),createdAt,updatedAt:iso(random(500)),
      group:g ? {id:'g'+g,name:'label'+g} : null,archivedAt:null,
      activeOrderKey:random(3) ? null : 'a'+random(6),activeOrderAt:iso(random(500)),
      pinOrderKey:random(3) ? null : 'p'+random(5),pinnedAt:random(5) ? null : createdAt,
      snoozedUntil:random(9) ? null : '2027-01-01',settledOverride:random(7) ? null : 'settled',
      settledAt:iso(random(500))}
  })
  const options=['g1','snoozed:g2','settled:g3']
  const shelves={pinned:[],active:[],snoozed:[],settled:[]}
  for (const t of rows) shelves[ref[section]({pinned:!!t.pinnedAt,settled:!!t.settledOverride,snoozed:!!t.snoozedUntil})].push(t)
  ref[lift](shelves.pinned,shelves.active)
  const expected=[
    ...ref[groupOrder](ref.sortPinnedThreadsByOrderKey(shelves.pinned)),
    ...ref[groupOrder](ref.sortActiveThreadsByOrderKey(shelves.active,undefined,rows),true)
  ]
  const output=wire.threadShelves(rows,options,now)
  const listed=output.filter(g=>['active','pinned'].includes(g.section)).flatMap(g=>g.items)
  assert.deepEqual(listed.map(t=>t.id),Array.from(expected,t=>t.id),'order fixture '+run)
  assert.deepEqual(output.flatMap(g=>g.items.map(t=>t.id)).sort(),rows.map(t=>t.id).sort())
  for(const g of output.filter(g=>g.name)) {
    const id=g.items[0].group.id
    assert.equal(g.collapsed,ref[collapsed](g.section,id,new Set(options)))
    assert.deepEqual(wire.nextGroupToggles(options,g.key),Array.from(ref[toggle](options,g.section,id)))
  }
}
assert.match(original('useFileTreeEntries.ts'), /input: \{ cwd, directoryPath: "" \}/)
assert.deepEqual(tree.listDirectoryInput('/fixture',''),{cwd:'/fixture',directoryPath:''})
assert.throws(()=>tree.listDirectoryInput('/fixture','../other'))
const entries = ['src/10.ts','src/2.ts','src/sub/demo.ts','src/sub','src','notes','README','readme2','readme10']
  .map(path=>({path,kind:['src','src/sub','notes'].includes(path)?'directory':'file',ignored:path==='notes'}))
assert.deepEqual(tree.directoryChildren(entries,'src').map(e=>e.path),['src/10.ts','src/2.ts','src/sub'])
let trees=0
for (const expanded of [new Set(),new Set(['src']),new Set(['src','src/sub'])]) {
  for (const matches of [null,new Set(),new Set(['src/sub/demo.ts']),new Set(['notes','src/2.ts'])]) {
    const rows = ref.flattenFileTree({nodes:ref.buildFileTree(entries),expanded,searchResultPaths:matches})
    const fields = (node,depth)=>[node.path,node.kind,node.name,depth,!!node.ignored]
    assert.deepEqual(tree.visibleFileTree(entries,expanded,matches).map(row=>fields(row,row.depth)),
      Array.from(rows,row=>fields(row.node,row.depth)))
    trees++
  }
}
console.log('File tree cases:',trees)
console.log('Android '+revision+': '+layouts+' viewport cases and '+cases+' deterministic thread lists agree')
