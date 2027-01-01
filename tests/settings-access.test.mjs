import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {pairingChoices,validateDelegation,connectionScopeError,endpointOrigin,peerDraft,peerLevels,
  routingEndpointKey,effectiveRouting,parsePullLink,routedPreview} from '../entry/src/main/ets/SettingsAccess.ts'

const scopes=['access:write','orchestration:read','access:read','filesystem:read']
const profile={environment:{environmentId:'synthetic'}}
const studio='https://one.fixture.invalid'

test('pairing rejects changed target, managed denial and grants absent from this session', () => {
  assert.equal(connectionScopeError(profile,'synthetic',scopes,false),'')
  assert.ok(connectionScopeError(profile,'different',scopes,false))
  assert.ok(connectionScopeError(profile,'synthetic',['access:read'],false))
  const local={...profile,managedPolicy:{limits:{clients:['desktop']}}}
  assert.ok(connectionScopeError(local,'synthetic',scopes,false))
  assert.equal(connectionScopeError(local,'synthetic',scopes,true),'')
  const managed={...profile,managedPolicy:{limits:{linkedEnvironments:false}}}
  assert.ok(connectionScopeError(managed,'synthetic',scopes,true))
  assert.equal(connectionScopeError(managed,'synthetic',scopes,false),'')
  assert.deepEqual(pairingChoices(['legacy','access:read','review:write','access:read']),['access:read'])
  assert.equal(validateDelegation(scopes,['orchestration:read']),true)
  for (const selected of [[],['access:write','settings:write'],['access:read','access:read'],['review:write']]) {
    assert.equal(validateDelegation(scopes,selected),false)
  }
  assert.equal(validateDelegation(['access:read'],['access:read']),false)
})

test('peer request rejects current host, embedded credentials, link fragments and non-enumerated access',()=>{
  assert.equal(endpointOrigin('https://ONE.fixture.invalid:443/'),studio)
  const two='https://two.fixture.invalid:444'
  for (const access of peerLevels) {
    assert.deepEqual(peerDraft(studio,two,' synthetic-code ',access),
      {url:two,pairingCode:'synthetic-code',access})
  }
  for (const address of [studio,studio+':443','http://insecure.test','https://user@fixture.invalid',
    two+'/path',two+'?u=1',two+'#eg','https://host:65536','https://.','https://studio..invalid']) {
    assert.throws(()=>peerDraft(studio,address,'synthetic-code','read-only'))
  }
  for (const code of ['','a b','https://two.fixture.invalid/pair#token=invalid']) {
    assert.throws(()=>peerDraft(studio,two,code,'read-only'))
  }
  assert.throws(()=>peerDraft(studio,two,'synthetic-code','unsupported'))
})

test('PR trust belongs to environment and connection. Match account, host, viewer and provider before preview',()=>{
  const key=routingEndpointKey('A',studio)
  const saved=JSON.stringify([key,'read-write'])
  assert.equal(effectiveRouting(key,saved),'read-write')
  assert.equal(effectiveRouting(routingEndpointKey('A',studio+':443/'),saved),'read-write')
  assert.equal(effectiveRouting(routingEndpointKey('A','https://different.invalid'),saved),'off')
  assert.equal(effectiveRouting(routingEndpointKey('B',studio),saved),'off')
  assert.equal(effectiveRouting('',saved),'off')
  assert.equal(effectiveRouting(key,'bad-json'),'off')
  assert.equal(effectiveRouting(key,JSON.stringify([key,'unknown'])),'off')
  const address='https://fixture.invalid/org/repo/pull/12'
  const ref=parsePullLink(address,'p0')
  assert.deepEqual(ref,{host:'fixture.invalid',repository:'org/repo',number:12,projectId:'p0'})
  const account={accountId:'qa',viewer:'viewer',provider:'github',host:'fixture.invalid'}
  assert.ok(routedPreview(ref,account,account))
  for (const key of Object.keys(account)) {
    assert.equal(routedPreview(ref,account,{...account,[key]:'other'}),false)
  }
  for (const url of [address+'?actor=qa',address.replace('org','..'),address.slice(0,-2)+'0',address.replace('https','http')]) {
    assert.throws(()=>parsePullLink(url,'p0'))
  }
})

test('settings mounts official access routes and holds generated bearer material only on the pairing page',()=>{
  const view=readFileSync(new URL('../entry/src/main/ets/pages/SettingsConnections.ets',import.meta.url),'utf8')
  assert.match(view,/privacySensitive\(true\)/)
  assert.match(view,/capture|generation/)
  assert.match(view,/clearTemporary\(\).*\{/)
  assert.match(view,/peerLinks\.link/)
  assert.match(view,/pullRequests\.routingIdentity/)
  assert.match(view,/pullRequests\.preview/)
  assert.doesNotMatch(view,/putSync\([^\n]*(credential|this\.link|this\.code)|console\.|openLink\(this\.link/)
  const first=view.indexOf('this.check(target,peer)')
  assert.ok(first>=0 && first<view.indexOf('await issueDevicePairing('))
})

import { selectPeer } from '../entry/src/main/ets/SettingsAccess.ts'

test('saved machine metadata excludes current Studio, stale identities and all session material',()=>{
  const candidate={key:'workspace-sample',origin:'https://target.fixture.invalid:443/',
    environmentId:'B',token:'must not become row data'}
  assert.deepEqual(selectPeer(candidate,'A',studio),
    {key:'workspace-sample',origin:'https://target.fixture.invalid',environmentId:'B'})
  for (const change of [{origin:studio},{origin:'http://qa.invalid'},{environmentId:'A'},{environmentId:''},{key:''}]) {
    assert.equal(selectPeer({...candidate,...change},'A',studio),undefined)
  }
  assert.equal(selectPeer(candidate,'',studio),undefined)
})

test('peer approvals use only the confirmed destination and revoke an unused device grant on failure',()=>{
  const source=readFileSync(new URL('../entry/src/main/ets/pages/SettingsConnections.ets',import.meta.url),'utf8')
  const before=source.indexOf('this.check(issuer,true)')
  const issue=source.indexOf('await issuePeerApproval(')
  const bind=source.indexOf('payload.expectedEnvironmentId')
  const send=source.indexOf("await taskWrite(target,'peerLinks.link'")
  assert.ok(before>=0 && before<issue && issue<bind && bind<send)
  assert.match(source,/if \(!completed && issuer && temporaryId\)/)
  assert.match(source,/revokeDevicePairing\(issuer,temporaryId\)/)
  assert.doesNotMatch(source,/@State\s+\w+\s*:\s*(?:Session|PairingOutput)/)
  assert.doesNotMatch(source,/oldSession|\.token\b|JSON\.stringify\((?:issuer|this\.session)\)/)
})
