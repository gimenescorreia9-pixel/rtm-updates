"""Diagnostico do AutoGuard original, sem substituir arquivos manualmente."""
import os, sys, time, hashlib, shutil, tempfile, traceback, subprocess, logging, types, marshal
from pathlib import Path
PROJECT = Path(r"E:\RTM\2.0.0_CANDIDATA")
sys.path.insert(0, str(PROJECT))
import rtm_filepack as source
from rtm_update import pending
from PyInstaller.archive.readers import CArchiveReader
local = Path(os.environ["LOCALAPPDATA"])
base = local / "RTM_AutoGuard"
app = local / "Programs" / "RTM"
store = local / "RTM_Reverse_v1"
def sha(p):
    with p.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()
logging.basicConfig(level=logging.INFO, format="%(levelname)s: %(message)s")
print("=== AUTOUPDATE ORIGINAL ===", flush=True)
print("Pendentes:", pending(store), flush=True)
if pending(store):
    raise SystemExit("Operacoes pendentes: protecao preservada.")
print("Manifesto local:", source.local_manifest(base)[0]["version"], flush=True)
target = source.read_remote()[0]
expected = target["files"]["RTM.exe"]
print("Manifesto remoto:", target["version"], "Hash:", expected, flush=True)
print("Executavel atual:", sha(app/"RTM.exe"), flush=True)
env = dict(os.environ)
env.pop("RTM_AUTOGUARD_START", None)
print("Acionando o AutoGuard instalado, sem substituir arquivos manualmente.", flush=True)
p = subprocess.Popen([str(base/"RTM_AutoGuard.exe")], cwd=str(base), env=env)
try:
    print("AutoGuard retornou:", p.wait(timeout=120), flush=True)
except subprocess.TimeoutExpired:
    raise SystemExit("AutoGuard ainda esta em execucao; confira a janela antes de prosseguir.")
time.sleep(2)
actual = sha(app/"RTM.exe")
print("Executavel apos AutoGuard:", actual, flush=True)
print("Manifesto apos AutoGuard:", source.local_manifest(base)[0]["version"], flush=True)
if actual == expected:
    print("[OK] AUTOUPDATE REAL FUNCIONOU. Confira o aviso na tela.", flush=True)
    raise SystemExit(0)
print("=== DIAGNOSTICO DO CODIGO EMBUTIDO NO AUTOGUARD ===", flush=True)
try:
    archive = CArchiveReader(str(base/"RTM_AutoGuard.exe"))
    pyz_name = next(n for n in archive.toc if n.lower().endswith(".pyz"))
    pyz = archive.open_embedded_archive(pyz_name)
    mod = types.ModuleType("rtm_filepack_instalado")
    mod.__file__ = str(PROJECT/"rtm_filepack.py")
    sys.modules[mod.__name__]=mod
    obj=pyz.extract("rtm_filepack")
    if isinstance(obj, bytes): obj=marshal.loads(obj)
    exec(obj,mod.__dict__)
    print("URL EMBUTIDA:", getattr(mod,"POINTER","ausente"), flush=True)
    print("REMOTE EMBUTIDO:", mod.read_remote()[0]["version"], flush=True)
    print("Testando o mesmo codigo em copia isolada; sem tocar historico.", flush=True)
    test=Path(tempfile.mkdtemp(prefix="RTM_DIAGNOSTICO_",dir=str(PROJECT)))
    testbase=test/"guard"; testapp=test/"app"
    testbase.mkdir()
    for n in ("manifest.json","manifest.sig","original.zip"):
        if (base/n).exists(): shutil.copy2(base/n,testbase/n)
    shutil.copytree(app,testapp)
    def report(message,value): print("TESTE:",message,value,flush=True)
    result=mod.apply(testbase,testapp,report,allow_remote=True)
    print("RESULTADO DO CODIGO EMBUTIDO:",result,flush=True)
    print("HASH DA COPIA:",sha(testapp/"RTM.exe"),flush=True)
    print("COPIA ISOLADA:",test,flush=True)
except Exception:
    traceback.print_exc()
print("O AutoGuard real nao atualizou. O diagnostico acima identifica a etapa real; nenhuma substituicao manual foi feita.",flush=True)
