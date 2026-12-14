# Distribuição RTM

Canal estável. Nenhuma atualização está autorizada até existir um instalador compilado, assinado e um manifesto compatível com o cliente.

1. Compilar e testar o instalador Windows.
2. Assinar o instalador com certificado confiável.
3. Gerar o manifesto com a ferramenta do RTM e verificar assinatura e SHA-256.
4. Publicar o instalador em GitHub Releases e o manifesto assinado no endereço configurado no cliente.
5. Testar atualização e recuperação em Windows antes de liberar o canal.

Nunca publicar chaves privadas, tokens, dados de clientes ou código-fonte do motor. O arquivo status.json é informativo e não autoriza instalação.
