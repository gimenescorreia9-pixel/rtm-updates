$ErrorActionPreference = 'Stop'
$repo = 'gimenescorreia9-pixel/rtm-updates'
$tag = 'filepack-v2.0.1'
$expectedStableSha = 'b990e32a78af4c9f45635ec46ec892a4b8cbf50a'
$projeto = 'E:\RTM\2.0.0_CANDIDATA'
$python = 'E:\robbo\RTM_CENTRAL_DESENVOLVIMENTO\VERSOES\AMBIENTE_TESTE_X64\Scripts\python.exe'
$saida = "E:\RTM\2.0.0_CANDIDATA\MIGRACAO_PUBLICACAO_2.0.1_20261226_235552"
$utf8 = New-Object System.Text.UTF8Encoding($false)
$activationAttempted = $false
function GhJson([string[]]$ArgsList) {
 $out = & gh @ArgsList
 if ($LASTEXITCODE -ne 0) { throw "Falha GitHub CLI (codigo $LASTEXITCODE)." }
 ($out -join "`n") | ConvertFrom-Json
}
function GhDo([string[]]$ArgsList) {
 & gh @ArgsList
 if ($LASTEXITCODE -ne 0) { throw "Falha GitHub CLI (codigo $LASTEXITCODE)." }
}
function GetPointer { GhJson @('api',"repos/$repo/contents/filepack/stable.json?ref=main") }
function AssertPointer {
 $p = GetPointer
 if ($p.sha -ne $expectedStableSha) { throw 'Canal stable mudou. Nenhuma sobrescrita sera feita.' }
 $p
}
function GetRelease {
 $meta=GhJson @('release','view',$tag,'--repo',$repo,'--json','databaseId,isDraft')
 $assets=@()
 for($page=1; ; $page++){
  $batch=@(GhJson @('api',"repos/$repo/releases/$($meta.databaseId)/assets?per_page=100&page=$page"))
  $assets+=@($batch | Where-Object { $_ -ne $null })
  if($batch.Count -lt 100){break}
 }
 [PSCustomObject]@{draft=$meta.isDraft; assets=$assets}
}
function CheckAssets($release,$files) {
 $lookup = @{}
 foreach($f in $files){$lookup[$f.Name]=$f}
 $seen = @{}
 $missingDigest = $false
 foreach($a in $release.assets){
  if(!$lookup.ContainsKey($a.name) -or $seen.ContainsKey($a.name)){throw "Asset inesperado: $($a.name)"}
  $f=$lookup[$a.name]
  if([long]$a.size -ne $f.Length){throw "Tamanho incorreto: $($a.name)"}
  if($a.state -ne 'uploaded'){throw "Asset incompleto: $($a.name)"}
  if($a.digest -and $a.digest -ne ('sha256:'+$f.BaseName)){throw "Hash remoto incorreto: $($a.name)"}
  if(!$a.digest){$missingDigest=$true}
  $seen[$a.name]=$true
 }
 if($seen.Count -ne $lookup.Count){throw 'FilePack remoto incompleto.'}
 if($missingDigest){
  $remoteDir=Join-Path $saida 'remote_verification'
  New-Item -ItemType Directory -Path $remoteDir -Force | Out-Null
  GhDo @('release','download',$tag,'--repo',$repo,'--pattern','*.bin','--dir',$remoteDir,'--skip-existing')
  foreach($f in $files){
   $download=Join-Path $remoteDir $f.Name
   if(!(Test-Path -LiteralPath $download -PathType Leaf) -or (Get-FileHash -LiteralPath $download -Algorithm SHA256).Hash.ToLowerInvariant() -ne $f.BaseName){throw "Verificacao remota falhou: $($f.Name)"}
  }
 }
}
try {
 if (!(Get-Command gh -ErrorAction SilentlyContinue)) { throw 'GitHub CLI nao encontrado. Nenhuma publicacao.' }
 GhDo @('auth','status')
 $originalPointer = AssertPointer
 Write-Host '=== REUTILIZANDO O CANDIDATO VALIDADO ===' -ForegroundColor Cyan
 if(!(Test-Path -LiteralPath "$saida\verification.json" -PathType Leaf)){throw 'Relatorio do candidato nao encontrado.'}
 if(!(Test-Path -LiteralPath "$PSScriptRoot\GERAR_FILEPACK.py" -PathType Leaf)){throw 'Gerador original nao encontrado na pasta E:\RTM_MIGRACAO.'}
 @'
"""Revalida manifesto, objetos e executavel do candidato antes de publicar."""
import base64, json, sys
from pathlib import Path
from GERAR_FILEPACK import inventory, digest
project, out = map(Path, sys.argv[1:])
sys.path.insert(0, str(project))
import rtm_filepack as fp
def read_manifest(path):
    env = json.loads(path.read_text(encoding="utf-8-sig"))
    return fp.verify_manifest(base64.b64decode(env["manifest"], validate=True),
                              base64.b64decode(env["signature"], validate=True))
old = read_manifest(out / "stable_2.0.0.json")
new = read_manifest(out / "stable.json")
report = json.loads((out / "verification.json").read_text(encoding="utf-8-sig"))
assert old['version'] == '2.0.0' and new['version'] == '2.0.1'
assert old['channel'] == new['channel'] == 'stable'
assert old['product'] == new['product']
assert report['version'] == '2.0.1' and report['smoke_test'] == 'PASS'
assert report['source_restored'] is True and report['published'] is False
assert report['manifest_sha256'] == digest(out / 'stable.json')
assert set(old['files']) == set(new['files'])
assert [n for n in sorted(new['files']) if old['files'][n] != new['files'][n]] == ['RTM.exe']
assert report['changed'] == report['downloaded'] == ['RTM.exe']
assert report['exe_sha256'] == new['files']['RTM.exe']
assert inventory(out/'dist'/'RTM') == (new['files'], new['sizes'])
assert inventory(out/'incremental_test'/'app') == (new['files'], new['sizes'])
assert digest(project/'main.py') == digest(out/'main.py.original.bak')
assert 'RTM_MIGRACAO_WEB' in (out/'main.py.candidato').read_text(encoding='utf-8-sig')
assert 'Continuar nesta versão' not in (out/'main.py.candidato').read_text(encoding='utf-8-sig')
expected = {new['files'][n] + '.bin' for n, size in new['sizes'].items() if size > 0}
objs = list((out/'objects').iterdir())
assert {p.name for p in objs} == expected
assert all(p.is_file() and digest(p) == p.stem for p in objs)
print('[OK] Assinatura, inventario, objetos e candidato obrigatorio conferidos.')
'@ | Set-Content -LiteralPath "$PSScriptRoot\VALIDAR_PUBLICACAO_RETOMADA.py" -Encoding UTF8
 & $python "$PSScriptRoot\VALIDAR_PUBLICACAO_RETOMADA.py" $projeto $saida
 if($LASTEXITCODE -ne 0){throw 'Validacao final falhou. Stable preservado.'}
 $consent = Read-Host 'O aviso apareceu e encerrou o RTM? ATENCAO: todos os clientes compativeis serao bloqueados e o novo instalador ainda nao esta disponivel. Digite PUBLICAR para ativar globalmente'
 if($consent -cne 'PUBLICAR'){Write-Host 'Publicacao cancelada. Stable preservado.';exit 0}
 $null = AssertPointer
 # Preserva exatamente o ponteiro original para auditoria.
 [IO.File]::WriteAllBytes("$saida\stable_original_github.json",[Convert]::FromBase64String($originalPointer.content))
 $files=@(Get-ChildItem -LiteralPath "$saida\objects" -Filter '*.bin' -File)
 if(!$files.Count){throw 'Nenhum objeto encontrado.'}
 Write-Host '=== PUBLICANDO RELEASE E CONFERINDO OBJETOS ===' -ForegroundColor Cyan
 # Se o tag ja existir, o comando falha em vez de sobrescrever o release.
 GhDo @('release','create',$tag,'--repo',$repo,'--draft','--latest=false','--title','RTM AutoUpdate 2.0.1','--notes','Aviso obrigatorio de migracao para RTM Web. Somente o RTM.exe foi modificado.')
 for($i=0;$i -lt $files.Count;$i+=12){
  $last=[Math]::Min($i+11,$files.Count-1)
  $paths=@($files[$i..$last] | ForEach-Object {$_.FullName})
  GhDo (@('release','upload',$tag,'--repo',$repo)+$paths)
  Write-Host "Objetos enviados: $($last+1)/$($files.Count)"
 }
 $release=GetRelease
 CheckAssets $release $files
 GhDo @('release','edit',$tag,'--repo',$repo,'--draft=false','--latest=false')
 $release=GetRelease
 if($release.draft){throw 'Release ainda em rascunho. Stable preservado.'}
 CheckAssets $release $files
 $null = AssertPointer
 Write-Host '=== ATIVANDO AUTOUPDATE GLOBAL ===' -ForegroundColor Cyan
 $payload=@{message='Ativar RTM 2.0.1 - migracao obrigatoria';branch='main';sha=$expectedStableSha;content=[Convert]::ToBase64String([IO.File]::ReadAllBytes("$saida\stable.json"))}
 [IO.File]::WriteAllText("$saida\payload.json",($payload|ConvertTo-Json -Compress),$utf8)
 $activationAttempted = $true
 GhDo @('api',"repos/$repo/contents/filepack/stable.json",'--method','PUT','--input',"$saida\payload.json")
 $confirmed=GetPointer
 if([Convert]::ToBase64String([Convert]::FromBase64String($confirmed.content)) -ne $payload.content){throw 'Nao foi possivel confirmar o ponteiro.'}
 $verification=Get-Content -LiteralPath "$saida\verification.json" -Raw | ConvertFrom-Json
 $verification.published=$true
 $verification | Add-Member -NotePropertyName stable_github_sha -NotePropertyValue $confirmed.sha
 $verification | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath "$saida\verification.json" -Encoding UTF8
 Write-Host 'RTM 2.0.1 ATIVADO GLOBALMENTE. Abra o RTM 2.0.0 INSTALADO PELO ATALHO NORMAL.' -ForegroundColor Green
 Write-Host "Relatorio: $saida\verification.json"
} catch {
 Write-Host "ERRO: $($_.Exception.Message)" -ForegroundColor Red
 if($activationAttempted){Write-Host 'A ativacao foi tentada. Confira o stable no GitHub antes de repetir.' -ForegroundColor Yellow}
 else{Write-Host 'Nenhuma alteracao no ponteiro stable foi realizada por este script.' -ForegroundColor Yellow}
 exit 1
}
