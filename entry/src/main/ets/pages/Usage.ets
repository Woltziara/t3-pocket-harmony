import { image } from '@kit.ImageKit'
import { common } from '@kit.AbilityKit'
import { saveDocument } from '../Photo'
import { limitPace } from '../UsageView'
import { UsageSourceEditor } from './UsageSourceEditor'
import { nativeLimitAccounts, mergeLimitAccounts, UsageBucket, TranscriptSource, LimitSource, LimitAccount } from '../Wire'
import { filteredUsage, rankedUsage, PeriodTotal, periodTotals, annualStats, AnnualHistory, AnnualStats } from '../UsageView'
import { i18n } from '@kit.LocalizationKit'
import { studioRead, subscribe } from '../Studio'
import { StudioCatalog, LimitRow, providerLimitRows, Session, UsageRow, UsageSummary, usageRows } from '../Wire'

const ink = $r('app.color.ui_text')
const grey = $r('app.color.ui_muted')
const fill = $r('app.color.ui_fill')
const accent = $r('app.color.ui_accent')

interface CatalogQuery {}
interface LimitOptions { usageLimitSources:boolean; omitKeybindings:boolean; sparseSettings:boolean }
interface LimitUpdate { type:string; payload?:LimitSnapshot }
interface LimitSnapshot { sources:LimitSource[] }
interface UsageQuery { sinceTime?: string; untilTime?: string; sinceDay: string; untilDay: string; timeZone: string; resolution: string; provisional: boolean; maxStaleMs: number }

function localDay(date: Date): string {
  return date.getFullYear() + '-' + ('0' + (date.getMonth() + 1)).slice(-2) + '-' + ('0' + date.getDate()).slice(-2)
}

@Component
export struct Usage {
  @Prop session: Session
  onExit: () => void = () => {}
  @Prop initialLimits: LimitRow[] = []
  @State limits: LimitRow[] = []
  @State limitsMessage: string = ''
  @State limitsBusy: boolean = false
  private stopSources?: () => void
  private limitsRevision: number = 0
  onPair: () => void = () => {}
  registerBack: (fn?: () => void) => void = () => {}
  @State view:string = 'limits'
  @State summary?:UsageSummary = undefined
  @State filterProvider:string = ''
  @State filterModel:string = ''
  @State wideUsage: boolean = false
  @State periods:PeriodTotal[] = []
  @State peak:number = 0
  @State nativeAccounts: LimitAccount[] = []
  @State sources: LimitSource[] = []
  @State detail:string = ''
  @State sourceId:string = ''
  @State revealAddress:boolean=false
  @State usedPercent:boolean=false
  @State accountId:string = ''
  @State annual?:AnnualStats = undefined
  @State annualStatus:string = ''
  @State exporting:boolean=false
  @State reportPage:number=0
  @State reportNote:string=''
  private annualId:number = 0
  @State days: number = 30
  @State rows: UsageRow[] = []
  @State busy: boolean = false
  @State status: string = ''
  @State dates: string = ''
  private revision: number = 0

  aboutToAppear(): void {
    this.registerBack(() => this.back())
    this.limits = this.initialLimits
    this.read(30)
    this.readLimits()
  }
  aboutToDisappear(): void {
    this.registerBack(undefined)
    this.revision++
    this.limitsRevision++
    this.stopSources?.()
    this.stopSources = undefined
    this.annualId++
  }

  back(): void {
    if (!this.detail) { this.onExit(); return }
    this.annualId++
    this.detail = this.detail === 'account' && this.sourceId ? 'source' : ''
  }

  async exportYear(): Promise<void> {
    if (this.exporting || !this.annual || this.annual.messages<20 || this.detail!=='year') return
    const revision=this.annualId
    const stats=this.annual
    const surface=new OffscreenCanvas(1080,1440)
    const pen=surface.getContext('2d')
    const encoder=image.createImagePacker()
    this.exporting=true
    this.reportNote=''
    let bitmap:image.PixelMap|undefined=undefined
    try {
      pen.fillStyle='#F6F7F3'
      pen.fillRect(0,0,1080,1440)
      pen.fillStyle='#182A2B'
      pen.font='bold 52px sans-serif'
      pen.fillText('T3 · 我的年度报告',72,125)
      pen.font='bold 132px sans-serif'
      pen.fillText(stats.messages.toLocaleString(),70,346,920)
      pen.font='36px sans-serif'
      pen.fillText('次提问  ·  '+stats.sessions+' 个会话  ·  '+stats.mobile+' 次来自手机',76,423,929)
      const values:string[]=['活跃天数','最长连续','最活跃时段','常用模型']
      const labels:string[]=[stats.days+' 天',stats.longest+' 天',stats.peakHour+' 时',stats.model]
      for (let i=0;i<values.length;i++) {
        const y=508+i*196
        pen.fillStyle=i===3?'#1F4945':'#E2EBE6'
        pen.fillRect(72,y,936,180)
        pen.fillStyle=i===3?'#FFFFFF':'#24443C'
        pen.font='30px sans-serif'
        pen.fillText(values[i],110,y+61)
        pen.font='bold 56px sans-serif'
        pen.fillText(labels[i],110,y+139,862)
      }
      pen.fillStyle='#36504D'
      pen.font='26px sans-serif'
      pen.fillText('T3 Pocket     ·     '+new Date().toLocaleDateString(),75,1360)
      bitmap=pen.getPixelMap(0,0,1080,1440)
      const options:image.PackingOption={format:'image/png',quality:100}
      const bytes=await encoder.packing(bitmap,options)
      if (revision!==this.annualId || this.detail!=='year') return
      const ctx=this.getUIContext().getHostContext() as common.UIAbilityContext
      const saved=await saveDocument(ctx,'T3-Wrapped.png',bytes)
      if (revision===this.annualId) this.reportNote=saved?'年度报告已保存':'已取消保存'
    } catch (e) {
      if (revision===this.annualId) this.reportNote='无法导出，请检查本机存储后重试'
    } finally {
      this.exporting=false
      bitmap?.release()
      encoder.release()
    }
  }

  @Builder
  accountLimits(account:LimitAccount) {
    if (account.email) {
      Button(this.revealAddress ? account.email : '••••••@••••••')
        .accessibilityText(this.revealAddress?'隐藏账号邮箱':'显示账号邮箱')
        .onClick(() => { this.revealAddress=!this.revealAddress })
    } else {
      Text(account.driver).fontColor(ink)
    }
    this.toggleLimitUnit()
    Text((account.models || []).join(' · ')).fontColor(grey)
    ForEach(providerLimitRows([{instanceId:account.id,status:'ready',displayName:account.driver,
      usageLimits:account.usageLimits}]),(limit:LimitRow) => { this.limitCard(limit) })
  }

  @Builder
  yearCard(title:string,value:string,subtitle:string) {
    Column({space:14}) {
      Text(title).fontSize(17).fontColor(grey)
      Text(value).fontSize(42).fontWeight(FontWeight.Bold).fontColor(ink)
        .maxLines(2).textOverflow({overflow:TextOverflow.Ellipsis})
      Text(subtitle).fontSize(16).fontColor(ink)
    }.height('100%').width('100%').alignItems(HorizontalAlign.Start)
      .justifyContent(FlexAlign.Center).padding(22).backgroundColor(fill).borderRadius(22)
  }

  async readYear(): Promise<void> {
    this.detail = 'year'
    this.reportNote=''
    this.reportPage=0
    const request = ++this.annualId
    this.annual = undefined
    this.annualStatus = '正在读取年度活动…'
    try {
      const query:CatalogQuery = {}
      const data = await studioRead(this.session,'server.getWrappedHistory',query) as AnnualHistory
      if (request !== this.annualId) return
      const stats = annualStats(data)
      this.annualStatus = stats.messages < 20 ? '需要至少 20 条有效提问才能生成报告' : ''
      this.annual = stats
    } catch (e) {
      if (request === this.annualId) this.annualStatus = '暂时无法读取年度记录，请检查配对权限和 Studio 版本'
    }
  }

  applyFilters(): void {
    if (!this.summary) return
    const result = filteredUsage(this.summary,this.filterProvider,this.filterModel)
    this.rows = rankedUsage(usageRows(result),this.view)
    this.periods = periodTotals(result.buckets)
    this.peak = this.periods.reduce((high:number,item:PeriodTotal) =>
      Math.max(high,this.view === 'cost' ? item.cost : item.tokens),0)
  }

  providers(): string[] {
    return Array.from(new Set<string>((this.summary?.buckets || []).map((b:UsageBucket) => b.provider)))
  }

  models(): string[] {
    const items = (this.summary?.buckets || []).filter((b:UsageBucket) => !this.filterProvider || b.provider === this.filterProvider)
    return Array.from(new Set<string>(items.map((b:UsageBucket) => b.model)))
  }

  @Builder
  tab(id:string,title:string) {
    Button(title).height(36).fontSize(14).layoutWeight(1).id('usage-tab-' + id)
      .fontColor(this.view === id ? ink : grey).backgroundColor(this.view === id ? $r('app.color.ui_canvas') : Color.Transparent)
      .onClick(() => { this.view = id; this.applyFilters() })
  }

  @Builder
  chartContent() {
    if (this.periods.length) {
      Scroll() {
        Row({space:6}) {
          ForEach(this.periods,(d:PeriodTotal) => {
            Column({space:4}) {
              Text(this.view === 'cost' ? (d.partial ? '未定价' : '$'+d.cost.toFixed(2)) : d.tokens.toLocaleString())
                .fontSize(12).fontColor(ink)
              Column().height(Math.max(1,(this.view === 'cost' ? d.cost : d.tokens)*(this.wideUsage ? 190 : 90)/(this.peak || 1)))
                .width(24).borderRadius(4).backgroundColor(accent)
              Text(d.key.length > 10 ? new Date(d.key).getHours()+'时' : d.key.slice(5)).fontSize(11).fontColor(grey)
            }.constraintSize({minWidth:44})
          },(d:PeriodTotal) => JSON.stringify(d))
        }.alignItems(VerticalAlign.Bottom)
      }.width('100%').height(this.wideUsage ? 260 : 156).scrollable(ScrollDirection.Horizontal).id('usage-chart')
    }
  }

  @Builder
  totals() {
    Column({space:6}) {
      if (this.rows.length) {
        Text(this.rows.reduce((sum: number, row: UsageRow) => sum + row.tokens, 0).toLocaleString() + ' tokens')
          .fontSize(26).fontColor(ink).fontWeight(FontWeight.Medium)
        Text('模型用量 · 费用估算（美元）').fontSize(13).fontColor(grey)
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  breakdown() {
    Row({space:6}) {
      Button(this.filterProvider || '所有提供方').height(40).layoutWeight(1).backgroundColor(fill).fontColor(ink)
        .bindMenu(this.providerMenu())
      Button(this.filterModel || '全部模型').height(40).layoutWeight(1).backgroundColor(fill).fontColor(ink)
        .bindMenu(this.modelMenu())
    }.width('100%')
    if (!this.busy && !this.rows.length && !this.status) Text('当前筛选没有用量记录').fontColor(grey)
    if (this.wideUsage) {
      Row({space:24}) {
        Column() { this.totals() }.width(288).padding(16).borderRadius(24).backgroundColor(fill)
        Column() { this.chartContent() }.layoutWeight(1)
      }.width('100%').alignItems(VerticalAlign.Top)
    } else {
      this.chartContent()
      this.totals()
    }
    ForEach(this.summary?.sources || [],(source:TranscriptSource,index:number) => {
      Text((source.fingerprint?.provider || '来源 '+(index+1))+' · '+source.status+
        ' · 会话 '+(source.distinctSessions ?? '—')+' · 扫描 '+(source.scannedFiles ?? '—')+
        ' · 跳过 '+(source.skippedFiles ?? '—')+' · 异常 '+(source.malformedRecords ?? '—'))
        .fontSize(13).fontColor(grey)
    },(source:TranscriptSource,index:number) => String(index)+JSON.stringify(source))
  }

  @Builder
  providerMenu() {
    Menu() {
      MenuItem({content:'所有提供方'}).onClick(() => { this.filterProvider=''; this.filterModel=''; this.applyFilters() })
      ForEach(this.providers(),(key:string) => {
        MenuItem({content:key}).onClick(() => { this.filterProvider=key; this.filterModel=''; this.applyFilters() })
      },(key:string) => key)
    }
  }

  @Builder
  modelMenu() {
    Menu() {
      MenuItem({content:'全部模型'}).onClick(() => { this.filterModel=''; this.applyFilters() })
      ForEach(this.models(),(key:string) => {
        MenuItem({content:key}).onClick(() => { this.filterModel=key; this.applyFilters() })
      },(key:string) => key)
    }
  }

  @Builder
  details() {
    Scroll() {
      Column({space:12}) {
        if (this.detail === 'year') {
          Text('我的 T3 年度报告').fontSize(23).fontColor(ink)
          if (this.annualStatus) Text(this.annualStatus).fontColor(grey)
          if (this.annual && this.annual.messages >= 20) {
            Swiper() {
              this.yearCard('你写下了',this.annual.messages.toLocaleString()+' 次提问',this.annual.sessions+' 个会话')
              this.yearCard('最长连续活跃',this.annual.longest+' 天','全年活跃 '+this.annual.days+' 天')
              this.yearCard('一天里最常见的提问时间',this.annual.peakHour+' 时','手机提问 '+this.annual.mobile+' 次')
              this.yearCard('最常用模型',this.annual.model,'统计基于当前已配对的 Studio')
            }.width('100%').height(222).autoPlay(false).loop(false).indicator(true).id('year-pages')
              .index(this.reportPage).onChange((index:number)=>{this.reportPage=index})
            Row({space:10}) {
              Button(this.reportPage===3?'重新播放':'下一页').onClick(()=>{this.reportPage=(this.reportPage+1)%4})
              Button(this.exporting?'正在导出…':'保存 PNG').enabled(!this.exporting).onClick(()=>this.exportYear())
            }.width('100%')
            if (this.reportNote) Text(this.reportNote).fontColor(grey)
            Text(this.annual.messages + ' 次提问 · ' + this.annual.sessions + ' 个会话').fontSize(20).fontColor(ink)
            Text('活跃 ' + this.annual.days + ' 天 · 最长连续 ' + this.annual.longest + ' 天').fontColor(ink)
            Text('手机提问 ' + this.annual.mobile + ' 次 · 最常用模型 ' + this.annual.model).fontColor(ink)
            Text('最活跃时段 ' + this.annual.peakHour + ' 时').fontColor(ink)
          }
        } else {
          if (!this.sourceId && this.detail === 'account') {
            ForEach(this.nativeAccounts.filter((item:LimitAccount) => item.id === this.accountId),(account:LimitAccount) => {
              this.accountLimits(account)
            },(account:LimitAccount) => JSON.stringify(account))
            if (!this.nativeAccounts.some((item:LimitAccount) => item.id === this.accountId)) Text('账号限额已不可用').fontColor(grey)
          }
          ForEach(this.sources.filter((src:LimitSource) => src.id === this.sourceId),(source:LimitSource) => {
            Text(source.label).fontSize(20).fontColor(ink)
            Text('当前 Studio · '+source.kind+' · '+new Date(source.checkedAt).toLocaleString()).fontSize(13).fontColor(grey)
            if (source.error) Text(source.error).fontColor(grey)
            if (this.detail==='source') {
              UsageSourceEditor({session:this.session,source:this.sourceId,done:(removed:boolean)=>{
                if (removed) this.detail=''
                this.readLimits()
              }})
            }
            ForEach(source.accounts,(account:LimitAccount) => {
              if (this.detail === 'source') {
                Button((account.email ? '••••••@••••••' : account.driver) + ' · ' + (account.plan || '查看限额')).width('100%')
                  .height(48).fontColor(ink).backgroundColor(fill)
                  .onClick(() => { this.revealAddress=false; this.accountId=account.id; this.detail='account' })
              } else if (account.id === this.accountId) {
                this.accountLimits(account)
              }
            },(item:LimitAccount) => JSON.stringify(item))
          },(source:LimitSource) => JSON.stringify(source))
          if (this.sourceId && !this.sources.some((src:LimitSource) => src.id === this.sourceId)) Text('来源已不可用').fontColor(grey)
        }
      }.width('100%').alignItems(HorizontalAlign.Start)
    }.layoutWeight(1).width('100%')
  }

  refresh(): void {
    this.read(this.days,true)
    this.readLimits()
  }

  async readLimits(): Promise<void> {
    const request = ++this.limitsRevision
    this.stopSources?.()
    this.stopSources = undefined
    this.limitsBusy = true
    this.limitsMessage = ''
    try {
      const query: CatalogQuery = {}
      const snapshot = await studioRead(this.session,'server.getConfig',query) as StudioCatalog
      if (request !== this.limitsRevision) return
      if (snapshot.environment?.environmentId !== this.session.environmentId || !Array.isArray(snapshot.providers)) {
        throw new Error('目录不匹配')
      }
      this.sources = (snapshot.usageLimitSources || []).map(mergeLimitAccounts)
      const options:LimitOptions = {usageLimitSources:true,omitKeybindings:true,sparseSettings:true}
      this.stopSources = subscribe(this.session,'subscribeServerConfig',options,(value:Object) => {
        const event = value as LimitUpdate
        if (request !== this.limitsRevision || event.type !== 'usageLimitSourcesUpdated') return
        if (event.payload && Array.isArray(event.payload.sources)) {
          this.sources = event.payload.sources.map(mergeLimitAccounts)
        }
      },() => {
        if (request === this.limitsRevision) this.limitsMessage = '账号限额实时更新中断，请刷新'
      })
      this.nativeAccounts = nativeLimitAccounts(snapshot.providers)
      this.limits = providerLimitRows(snapshot.providers)
      if (!this.limits.length) this.limitsMessage = 'Studio 暂未提供订阅限额'
    } catch (e) {
      if (request === this.limitsRevision) this.limitsMessage = '订阅限额更新失败，请刷新'
    } finally {
      if (request === this.limitsRevision) this.limitsBusy = false
    }
  }

  @Builder
  toggleLimitUnit() {
    Button(this.usedPercent?'切换到剩余比例':'切换到已用比例').fontSize(14)
      .fontColor(accent).backgroundColor(fill).onClick(() => { this.usedPercent=!this.usedPercent })
  }

  @Builder
  limitCard(item: LimitRow) {
    Column({space:6}) {
      Row({space:10}) {
        Text(item.title + ' · ' + item.label).fontSize(14).fontColor(ink).layoutWeight(1)
        if (item.remaining !== undefined) {
          Text((this.usedPercent?'已用 ':'剩余 ') + Number((this.usedPercent?100-item.remaining:item.remaining).toFixed(1)) + '%').fontSize(14).fontColor(ink)
        }
      }.width('100%')
      if (item.remaining !== undefined) {
        Progress({value:this.usedPercent?100-item.remaining:item.remaining,total:100,type:ProgressType.Linear}).width('100%').color(accent)
      }
      if (item.reset && item.durationMinutes && item.remaining !== undefined) {
        Text(limitPace(item.reset,item.durationMinutes,item.remaining,Date.now())).fontSize(13).fontColor(grey)
      }
      if (item.overage) Text('超出限额后继续按量计费').fontSize(13).fontColor(grey)
      if (item.reset && Number.isFinite(Date.parse(item.reset))) {
        Text('重置于 ' + new Date(item.reset).toLocaleString()).fontSize(12).fontColor(grey)
      }
      if (item.checkedAt && Number.isFinite(Date.parse(item.checkedAt))) {
        Text('检查于 ' + new Date(item.checkedAt).toLocaleString()).fontSize(12).fontColor(grey)
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding(12).backgroundColor(fill).borderRadius(14)
  }

  async read(days: number, refresh: boolean = false): Promise<void> {
    const request = ++this.revision
    this.days = days
    this.busy = true
    this.rows = []
    this.summary = undefined
    this.periods = []
    this.status = ''
    this.dates = ''
    let stage = '无法取得设备时区'
    const end = new Date()
    const start = new Date(end.getFullYear(), end.getMonth(), end.getDate() - days + 1)
    try {
      const timeZone = i18n.getTimeZone().getID()
      if (!timeZone) throw new Error('缺少时区')
      stage = '无法连接 Studio 用量服务'
      if (request !== this.revision) return
      const query: UsageQuery = {sinceDay:localDay(start), untilDay:localDay(end), timeZone:timeZone, resolution:'day',provisional:!refresh,maxStaleMs:refresh ? 0 : 60000}
      if (days === 1) {
        const until = new Date(Math.floor(end.getTime() / 60000) * 60000)
        const since = new Date(until.getTime() - 86400000)
        query.resolution = 'hour'
        query.sinceTime = since.toISOString()
        query.untilTime = until.toISOString()
        query.sinceDay = localDay(since)
        query.untilDay = localDay(until)
      }
      const summary = await studioRead(this.session,'server.getUsageSummary',query) as UsageSummary
      if (request !== this.revision) return
      stage = 'Studio 返回的日期范围与请求不符'
      if (summary.sinceDay !== query.sinceDay || summary.untilDay !== query.untilDay) {
        throw new Error('日期不匹配')
      }
      stage = 'Studio 用量格式不兼容，版本 ' + String(summary.contractVersion || '未知')
      this.rows = usageRows(summary)
      this.summary = summary
      this.applyFilters()
      this.dates = summary.sinceDay + ' 至 ' + summary.untilDay
      if (summary.accessRequests?.length) this.status = '部分提供方需要在 Studio 中授权读取用量'
      else if (summary.sources.some(source => source.status !== 'ok' || source.refreshing)) {
        this.status = '部分来源仍在更新或暂时无法读取'
      } else if (!this.rows.length) this.status = '这段时间没有用量记录'
    } catch (e) {
      if (request === this.revision) {
        const reason = (e as Error).message
        this.status = reason.startsWith('读取失败：') || reason === '用量数据不完整' ? reason : stage
      }
    } finally {
      if (request === this.revision) this.busy = false
    }
  }

  @Builder
  period(days: number, label: string) {
    Button(label,{type:ButtonType.Normal}).fontSize(13).height(34).layoutWeight(1)
      .padding({left:2,right:2}).borderRadius(17).id('usage-window-'+days)
      .fontWeight(this.days === days ? FontWeight.Bold : FontWeight.Medium)
      .backgroundColor(this.days === days ? $r('app.color.ui_selected') : Color.Transparent)
      .fontColor(this.days === days ? accent : ink).onClick(() => this.read(days))
  }

  build() {
    Column({space:12}) {
      Row({space:8}) {
        Button('‹').width(48).height(48).fontSize(24).fontColor(ink).backgroundColor(Color.Transparent)
          .accessibilityText('返回').onClick(() => this.back())
        Text('用量').fontSize(21).fontColor(ink).fontWeight(FontWeight.Medium).layoutWeight(1)
        Button('刷新').height(44).fontSize(14).backgroundColor(Color.Transparent).fontColor(accent)
          .enabled(!this.busy && !this.limitsBusy).onClick(() => {
            if (this.detail === 'year') this.readYear()
            else this.refresh()
          })
      }.width('100%')
      if (this.detail) {
        this.details()
      } else {
      Row() {
        this.tab('cost','费用')
        this.tab('tokens','令牌')
        this.tab('limits','限额')
      }.width('100%').height(42).padding(3).borderRadius(21).backgroundColor(fill)
      List({space:8}) {
        if (this.view === 'limits') {
        ListItem() {
          Column({space:10}) {
            Text('订阅限额').fontSize(18).fontWeight(FontWeight.Medium).fontColor(ink)
            if (this.limitsBusy) {
              Row({space:8}) {
                LoadingProgress().width(22).height(22).color(accent)
                Text(this.limits.length ? '正在更新 Studio 数据…' : '正在读取 Studio 的订阅限额…').fontColor(grey).fontSize(13)
              }
            }
            if (this.limitsMessage) Text(this.limitsMessage).fontSize(14).fontColor(grey)
          }.alignItems(HorizontalAlign.Start).width('100%')
        }
        ListItem() { this.toggleLimitUnit() }
        ForEach(this.limits,(item: LimitRow) => {
          ListItem() { this.limitCard(item) }
        },(item: LimitRow,index: number) => String(index) + JSON.stringify(item))
        ForEach(this.nativeAccounts,(item:LimitAccount) => {
          ListItem() {
            Button(item.driver + ' · ' + (item.plan || '查看限额')).height(48).width('100%').fontColor(ink)
              .backgroundColor(fill).onClick(() => {
                this.revealAddress=false
                this.sourceId=''
                this.accountId=item.id
                this.detail='account'
              })
          }
        },(item:LimitAccount) => JSON.stringify(item))
        ForEach(this.sources,(item:LimitSource) => {
          ListItem() {
            Button(item.label + ' · ' + item.accounts.length + ' 个账号').height(48).width('100%').fontColor(ink)
              .backgroundColor(fill).onClick(() => { this.sourceId=item.id; this.detail='source' })
          }
        },(item:LimitSource) => item.id)
        ListItem() { Button('年度报告').height(46).width('100%').fontColor(accent).backgroundColor(fill).onClick(() => this.readYear()) }
        } else {
        ListItem() {
          Column({space:10}) {
            Text('模型用量').fontSize(18).fontWeight(FontWeight.Medium).fontColor(ink).margin({top:12})
            Row() {
              this.period(1,'24 小时')
              this.period(7,'近 7 天')
              this.period(30,'近 30 天')
              this.period(90,'近 90 天')
            }.width('100%').height(40).padding(3).borderRadius(20).backgroundColor(fill).id('usage-window-track')
            this.breakdown()
            if (this.dates) Text(this.dates).fontSize(13).fontColor(grey)
            if (this.busy) LoadingProgress().width(26).height(26).color(accent)
            if (this.status) Text(this.status).fontSize(14).fontColor(grey)
            if (this.status.includes('diagnostics:read')) {
              Button('更新连接').height(44).fontColor(accent).backgroundColor(fill).onClick(() => this.onPair())
            }
          }.alignItems(HorizontalAlign.Start).width('100%')
        }
        ForEach(this.rows,(row: UsageRow) => {
          ListItem() {
            Row({space:12}) {
              Column({space:4}) {
                Text(row.name).fontColor(ink).fontSize(15).maxLines(2).textOverflow({overflow:TextOverflow.Ellipsis})
                Text(row.tokens.toLocaleString() + ' tokens').fontSize(13).fontColor(grey)
              }.alignItems(HorizontalAlign.Start).layoutWeight(1)
              Text(row.incomplete ? '计价不完整' : '$' + row.cost.toFixed(2)).fontSize(14).fontColor(ink)
            }.width('100%').padding(12).backgroundColor(fill).borderRadius(12)
          }
        },(row: UsageRow) => JSON.stringify(row))
        }
      }.width('100%').layoutWeight(1)
      }
    }.width('100%').constraintSize({maxWidth:1080}).height('100%').padding(16).alignItems(HorizontalAlign.Start)
      .onAreaChange((old:Area,area:Area) => { this.wideUsage = Number(area.width) >= 600 })
      .backgroundColor($r('app.color.ui_canvas'))
  }
}
