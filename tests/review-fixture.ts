// Isolated loopback test transport only. All mutations end in this object's in-memory state.
export class ReviewMock {
  private root='/fixture/1'
  private project='p1'
  private turn=0
  private head='a123456789a123456789a123456789a123456789'
  private ref={projectId:'p1',host:'forge.test',repository:'qa/pocket',number:73}
  private issue={projectId:'p1',tracker:'github',host:'forge.test',scope:'qa/pocket',key:'42'}
  private states=[{name:'Todo',category:'open'},{name:'Done',category:'closed'}]
  private author={login:'qa-user',name:'QA'}
  private reviewers=[{id:'review-1',kind:'user',login:'qa-reviewer',isRequested:false}]
  private labels=[{name:'qa-ui',isApplied:false}]
  private comment(body:string){return {id:'c'+(++this.turn),createdAt:'2026-12-30T10:00:00Z',body,author:this.author}}
  private thread={id:'discussion-1',path:'src/one.ts',line:1,side:'right',isResolved:false,canResolve:true,
    comments:[this.comment('QA discussion')],nextCommentsCursor:'cursor-1'}
  private issueDetail:any={...this.issue,title:'QA issue',displayKey:'#42',writable:true,states:this.states,
    state:this.states[0],author:this.author,body:'QA body',labels:[],assignees:[],comments:[this.comment('QA latest')],
    commentsCursor:'older',linkedPullRequests:[{...this.ref,title:'QA change'}],
    capabilities:{labels:true,assignees:true,edit:true,comment:true},
    viewerPermissions:{labels:true,assignees:true,edit:true,comment:true,setState:true}}
  private detail:any={...this.ref,title:'QA change',body:'QA description',provider:'github',viewer:'qa-user',
    state:'open',headSha:this.head,author:this.author,headBranch:'qa/patch',baseBranch:'main',additions:2,deletions:1,
    changedFiles:2,labels:[],reviewers:[],capabilities:{edit:{changeRequest:true},labels:true,comment:true,
      reviewers:{request:true,listCandidates:true},review:{verdicts:['comment','approve'],inlineComment:true,rangeComment:true,reply:true,resolve:true}},
    viewerPermissions:{comment:true,resolve:true,requestReviewers:true,editChangeRequest:true,verdicts:['comment','approve'],labels:true}}
  private activity=this.thread.comments.slice(0,0)
  private branch='main'
  private refs=['main','qa/ref','feature/calendar']
  private files=[{path:'src/one.ts',insertions:1,deletions:1},{path:'src/two.ts',insertions:1,deletions:0}]
  private patch=(i:number)=>'diff --git a/src/'+(i===1?'one':'two')+'.ts b/src/'+(i===1?'one':'two')+'.ts\n'+
    (i===1?'--- a/src/one.ts\n+++ b/src/one.ts\n@@ -1 +1 @@\n-before\n+after':'--- a/src/two.ts\n+++ b/src/two.ts\n@@ -0,0 +1 @@\n+second')
  diff(c:any){
    if(c.projectId!=='p1'||c.number!==73||c.repository!=='qa/pocket') throw Error('unexpected PR')
    const second=c.cursor==='page-2'||c.path==='src/two.ts'
    return {patch:this.patch(second?2:1),nextCursor:second||c.path?null:'page-2',truncated:false}
  }
  serve(tag:string,c:any,ws:any,ok:(value:object)=>unknown,fail:()=>unknown,chunk:(data:object)=>string):boolean {
    const yes=(value:object={})=>{ok(value);return true}
    const no=()=>{fail();return true}
    if(!c)return false
    if(tag==='pullRequests.list'||tag==='issues.list'){
      const pr=tag==='pullRequests.list'
      const filtered=pr?c.filters?.author==='qa-user':c.assignee==='qa-user'
      const row=pr?this.detail:this.issueDetail
      const marker=(filtered?'Filtered ':'')+row.title
      return yes({entries:(!c.projectId||c.projectId===this.project)?[{...row,title:marker}]:[],providers:[{configured:true}],
        trackers:[{configured:true}],scopes:[{...this.issue}],errors:[],nextCursors:{}})
    }
    if(tag==='pullRequests.filterOptions')return yes({authors:[this.author],labels:this.labels,truncated:false})
    if(tag==='issues.candidates')return yes({assignees:[{...this.author,id:'qa-person'}],labels:this.labels,truncated:false})
    if(tag.startsWith('issues.')){
      if(c.projectId!==this.project||c.key!==this.issue.key||c.scope!==this.issue.scope)return no()
      const issue=this.issueDetail
      if(tag==='issues.detail')return yes(issue)
      if(tag==='issues.comments')return yes({comments:[this.comment('QA older')],nextCursor:null})
      if(tag==='issues.setState'&&this.states.some(row=>row.name===c.state)){
        issue.state={name:c.state};return yes()
      }
      if(tag==='issues.comment'&&c.body){issue.comments.push(this.comment(c.body));return yes()}
      if(tag==='issues.update'){
        if(c.title)issue.title=c.title
        if(c.body!==undefined)issue.body=c.body
        if(c.labels)issue.labels=c.labels.map((name:string)=>({name}))
        if(c.assignees)issue.assignees=c.assignees.map((id:string)=>({login:id==='qa-person'?'qa-user':id}))
        return yes()
      }
      return no()
    }
    if(tag.startsWith('pullRequests.')){
      if(c.projectId!==this.project||c.number!==73||c.repository!==this.ref.repository)return no()
      if(tag==='pullRequests.detail')return yes(this.detail)
      if(tag==='pullRequests.activity')return yes({comments:this.activity,reviewThreads:[this.thread],commits:[]})
      if(tag==='pullRequests.threadComments'&&c.threadId===this.thread.id&&c.cursor==='cursor-1'){
        return yes({comments:[this.comment('QA page two')],nextCursor:null})
      }
      if(tag==='pullRequests.replyToThread'&&c.threadId===this.thread.id&&c.body){
        this.thread.comments.push(this.comment(c.body));return yes()
      }
      if(tag==='pullRequests.setThreadResolution'&&c.threadId===this.thread.id&&typeof c.resolved==='boolean'){
        this.thread.isResolved=c.resolved;return yes()
      }
      if(tag==='pullRequests.reviewGuide'||tag==='pullRequests.generateReviewGuide')return yes({
        currentHeadSha:this.head,guide:{headSha:this.head,stops:[
          {title:'QA stop one',summary:'QA summary',questions:['QA question'],files:[{path:'src/one.ts'}],
            excerpts:[{path:'src/one.ts',start:1,end:1,caption:'sample',side:'new'}]},
          {title:'QA stop two',summary:'QA summary two',questions:['QA question two']}]}})
      if(tag==='pullRequests.reviewerCandidates')return yes({candidates:this.reviewers,truncated:false})
      if(tag==='pullRequests.labelCandidates')return yes({candidates:this.labels,truncated:false})
      if(tag==='pullRequests.setLabels'&&c.labels?.includes('qa-ui')){
        this.labels[0].isApplied=!!c.applied
        this.detail.labels=c.applied?[{name:'qa-ui'}]:[]
        return yes()
      }
      if(tag==='pullRequests.requestReviewers'&&c.reviewers?.[0]?.id==='review-1'){
        this.reviewers[0].isRequested=!!c.requested
        this.detail.reviewers=c.requested?[{login:'qa-reviewer'}]:[]
        return yes()
      }
      if(tag==='pullRequests.comment'&&c.body){this.activity.push(this.comment(c.body));return yes()}
      if(tag==='pullRequests.update'){
        if(c.title)this.detail.title=c.title
        if(c.body!==undefined)this.detail.body=c.body
        return yes()
      }
      if(tag==='pullRequests.submitReview'&&c.expectedHeadSha===this.head&&
        (c.comments?.[0]?.position?.newLine===1 || c.body.trim())){
        this.activity.push(this.comment('QA review saved'))
        this.detail.checks=[{name:'QA review saved'}]
        return yes()
      }
      return no()
    }
    if(tag==='orchestration.getTurnDiff')return yes({...c,diff:this.patch(1)})
    if(tag==='orchestration.dispatchCommand'&&c.type?.startsWith('thread.pull-request.')){
      if(c.host!=='forge.test'||c.repository!=='qa/pocket'||c.number!==73)return no()
      return yes({sequence:1})
    }
    if(tag==='orchestration.dispatchCommand'&&c.type==='thread.metadata.update'&&c.branch)return yes({sequence:1})
    if(!['vcs.refreshStatus','vcs.listRefs','vcs.switchRef','vcs.createRef','review.getDiffPreview','git.runStackedAction'].includes(tag))return false
    // Other projects (including the schedule editor) own their own branch fixtures.
    if(tag==='vcs.listRefs'&&c.cwd!==this.root)return false
    if(c.cwd!==this.root)return no()
    if(tag==='vcs.refreshStatus')return yes({refName:this.branch,isRepo:true,isDefaultRef:this.branch==='main',headSha:this.head,
      hasWorkingTreeChanges:this.files.length>0,hasUpstream:true,aheadCount:0,behindCount:0,pr:null,
      workingTree:{files:this.files,fileCount:this.files.length,insertions:2,deletions:1}})
    if(tag==='vcs.listRefs')return yes({isRepo:true,refs:this.refs.map(name=>({name,current:this.branch===name,
      isDefault:name==='main'})),nextCursor:null})
    if(tag==='vcs.switchRef'||tag==='vcs.createRef'){
      if(!c.refName)return no()
      if(tag==='vcs.createRef'&&c.switchRef)this.refs.push(c.refName)
      if(!this.refs.includes(c.refName))return no()
      this.branch=c.refName
      return yes({refName:this.branch})
    }
    if(tag==='review.getDiffPreview')return yes({sources:[{diff:this.patch(1)+String.fromCharCode(10)+this.patch(2)}]})
    if(tag==='git.runStackedAction'){
      if(c.expectedBranch!==this.branch||c.action!=='commit'||!c.filePaths?.length)return no()
      this.files=this.files.filter(file=>!c.filePaths.includes(file.path))
      ws.send(chunk({kind:'action_finished',actionId:c.actionId,cwd:c.cwd,action:c.action,
        result:{action:c.action,branch:{status:'skipped'},commit:{status:'created'}}}))
      return true
    }
    return false
  }
}
