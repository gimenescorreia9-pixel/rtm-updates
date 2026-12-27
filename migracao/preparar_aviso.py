"""RTM 2.0.0: prepara candidato de aviso de migração, sem publicar."""
import argparse
import ast
import hashlib
from pathlib import Path

EXPECTED = "817371275c2bb071151fb1e10e8425b8418adfacf6987928ed475543c15eba3b"
ANCHOR = " window=App();window.show();sys.exit(app.exec())"
BLOCK = ''' # RTM_MIGRACAO_WEB: exibir antes de iniciar a janela do robô.
 aviso = QMessageBox()
 aviso.setWindowTitle("RTM | Atualização importante")
 aviso.setIcon(QMessageBox.Icon.Information)
 aviso.setText("O RTM clássico para Windows foi descontinuado.")
 aviso.setInformativeText(
  "O Robô Trader Mágico agora tem uma nova versão unificada para Windows e celular. "
  "Sua licença continua válida de acordo com o plano contratado. "
  "Acesse o site oficial para baixar a nova versão."
 )
 baixar = aviso.addButton("Baixar nova versão", QMessageBox.ButtonRole.AcceptRole)
 aviso.addButton("Continuar nesta versão", QMessageBox.ButtonRole.RejectRole)
 aviso.exec()
 if aviso.clickedButton() is baixar:
  if QDesktopServices.openUrl(QUrl("https://robotradermagico.com.br/download.html")):
   sys.exit(0)
  QMessageBox.warning(None, "RTM", "Abra robotradermagico.com.br/download.html no navegador.")
'''

def inject(source):
    if source.count(ANCHOR) != 1 or "RTM_MIGRACAO_WEB" in source:
        raise ValueError("Ponto de inicialização diferente; nenhuma alteração realizada.")
    result = source.replace(ANCHOR, BLOCK + ANCHOR, 1)
    ast.parse(result)
    return result

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    raw = args.source.read_bytes()
    if hashlib.sha256(raw).hexdigest() != EXPECTED:
        raise SystemExit("Fonte não corresponde à base 2.0.0 conhecida. Nada alterado.")
    if args.output.resolve() == args.source.resolve():
        raise SystemExit("A saída precisa ser separada da fonte original.")
    result = inject(raw.decode("utf-8-sig").replace("\r\n", "\n"))
    encoding = "utf-8-sig" if raw.startswith(b"\xef\xbb\xbf") else "utf-8"
    if b"\r\n" in raw:
        result = result.replace("\n", "\r\n")
    with args.output.open("xb") as out:
        out.write(result.encode(encoding))
    print("Candidato preparado. Nada publicado. Compilar, assinar e validar antes de ativar.")

if __name__ == "__main__":
    main()
