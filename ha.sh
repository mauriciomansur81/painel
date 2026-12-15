#!/data/data/com.termux/files/usr/bin/bash
# Ajuda para o Home Assistant no Termux (S9 do Mauricio)
# Uso: curl -sL mauriciomansur81.github.io/painel/ha.sh | bash

ok()   { echo; echo "  OK: $1"; }
aviso(){ echo; echo "  ATENCAO: $1"; }
erro() { echo; echo "  ERRO: $1"; echo "  >>> Mande um print desta tela para o Claude."; exit 1; }

PASTA="$HOME/HomeAssistant-Termux"
CONFIG="$PASTA/haconfig"
VERSAO_SONOFF="3.13.3"

echo "=============================================="
echo "  Preparando o Home Assistant (aguarde)..."
echo "=============================================="

# 1. Ferramentas
for p in curl unzip; do
  command -v "$p" >/dev/null 2>&1 || pkg install -y "$p" >/dev/null 2>&1 || erro "nao consegui instalar $p"
done
ok "ferramentas prontas"

# 2. Pasta do Home Assistant
[ -f "$PASTA/home-assistant-core.sh" ] || erro "nao achei a pasta HomeAssistant-Termux"
mkdir -p "$CONFIG/custom_components" || erro "nao consegui criar a pasta de configuracao"
ok "pasta de configuracao: $CONFIG"

# 3. Instalar o SonoffLAN
TMP="$(mktemp -d)"
curl -sfL -o "$TMP/sonoff.zip" "${SONOFF_URL:-https://github.com/AlexxIT/SonoffLAN/archive/refs/tags/v$VERSAO_SONOFF.zip}" || erro "falhou o download do SonoffLAN"
unzip -q "$TMP/sonoff.zip" -d "$TMP" || erro "falhou ao descompactar o SonoffLAN"
rm -rf "$CONFIG/custom_components/sonoff"
mv "$TMP"/SonoffLAN-*/custom_components/sonoff "$CONFIG/custom_components/" || erro "falhou ao copiar o SonoffLAN"
rm -rf "$TMP"
[ -f "$CONFIG/custom_components/sonoff/manifest.json" ] || erro "o SonoffLAN nao ficou no lugar certo"
ok "SonoffLAN $VERSAO_SONOFF instalado"

# 4. Correcao para Android antigo (erros 'Function not implemented')
if ! grep -q "PROOT_NO_SECCOMP" "$PASTA/home-assistant-core.sh"; then
  sed -i '2i export PROOT_NO_SECCOMP=1' "$PASTA/home-assistant-core.sh" || erro "nao consegui aplicar a correcao"
fi
sed -i 's#Asia/Seoul#America/Sao_Paulo#' "$PASTA/home-assistant-core.sh"
ok "correcao para o Android aplicada"

# 5. Ligar sozinho quando o S9 reiniciar (Termux:Boot)
mkdir -p "$HOME/.termux/boot"
printf '#!/data/data/com.termux/files/usr/bin/sh\ntermux-wake-lock\nnohup ~/painel-atualiza.sh >/dev/null 2>&1 &\ncd ~/HomeAssistant-Termux\n./home-assistant-core.sh > ~/ha.log 2>&1\n' > "$HOME/.termux/boot/iniciar-ha.sh"
chmod +x "$HOME/.termux/boot/iniciar-ha.sh"
ok "inicio automatico configurado"


# 6. Painel do iPad servido pelo Home Assistant
mkdir -p "$CONFIG/www"
for f in index.html radio.html certificado.html; do
  curl -sfL -o "$CONFIG/www/$f.novo" "${PAINEL_URL:-https://raw.githubusercontent.com/mauriciomansur81/painel/main}/$f?t=$(date +%s)" && [ -s "$CONFIG/www/$f.novo" ] && mv "$CONFIG/www/$f.novo" "$CONFIG/www/$f" || { rm -f "$CONFIG/www/$f.novo"; erro "falhou o download do painel ($f). Veja se o S9 tem espaco livre."; }
done
VER="$(grep -o 'painel-versao:[A-Za-z0-9-]*' "$CONFIG/www/index.html" | head -1 | cut -d: -f2)"
ok "painel do iPad copiado para o Home Assistant (versao ${VER:-antiga})"
# 5b. Painel do iPad se atualiza sozinho (baixa a versao nova do GitHub a cada 30 min)
cat > "$HOME/painel-atualiza.sh" <<EOF2
#!/data/data/com.termux/files/usr/bin/sh
W="$CONFIG/www"
while true; do
  for f in index.html radio.html certificado.html; do
    if curl -sfL -m 60 -o "\$W/\$f.novo" "https://raw.githubusercontent.com/mauriciomansur81/painel/main/\$f?t=\$(date +%s)" && [ -s "\$W/\$f.novo" ] && { [ "\$f" != index.html ] || grep -q painel-versao "\$W/\$f.novo"; }; then
      mv "\$W/\$f.novo" "\$W/\$f"
    else
      rm -f "\$W/\$f.novo"
    fi
  done
  sleep 1800
done
EOF2
chmod +x "$HOME/painel-atualiza.sh"
pkill -f painel-atualiza.sh 2>/dev/null
nohup "$HOME/painel-atualiza.sh" >/dev/null 2>&1 &
ok "painel do iPad vai se atualizar sozinho"

# 7. Login automatico para aparelhos da rede de casa (o iPad nao precisa de senha)
CFGY="$CONFIG/configuration.yaml"
touch "$CFGY"
if grep -q "trusted_networks" "$CFGY"; then
  ok "login automatico ja estava ativo"
elif grep -q "^homeassistant:" "$CFGY"; then
  aviso "seu configuration.yaml ja tem 'homeassistant:'. Nao mexi. Mande um print para o Claude."
else
  cat >> "$CFGY" <<'YAML'

# Painel do iPad: aparelhos da rede de casa entram sem senha
homeassistant:
  auth_providers:
    - type: homeassistant
    - type: trusted_networks
      trusted_networks:
        - 192.168.0.0/16
        - 10.0.0.0/8
        - 172.16.0.0/12
        - 127.0.0.1
YAML
  ok "login automatico ativado para a rede de casa"
fi

# 8. O que ja esta salvo
if [ -d "$CONFIG/.storage" ] && [ -n "$(ls -A "$CONFIG/.storage" 2>/dev/null)" ]; then
  ok "o Home Assistant esta salvando os dados ($(ls "$CONFIG/.storage" | wc -l) arquivos)"
else
  aviso "ainda nao ha dados salvos. Depois de criar o usuario, rode este comando de novo para conferir."
fi

IP="$(ifconfig wlan0 2>/dev/null | awk '/inet /{print $2; exit}')"
[ -n "$IP" ] || IP="192.168.68.137"

# 8b. Seguranca: nao liga se o celular estiver quase sem espaco
LIVRE_KB="$(df -k "$HOME" 2>/dev/null | awk 'NR==2{print $4}')"
if [ -n "$LIVRE_KB" ] && [ "$LIVRE_KB" -lt 1500000 ]; then
  erro "o celular esta com pouco espaco livre. Rode antes: curl -sL mauriciomansur81.github.io/painel/limpar.sh | bash"
fi

# 9. Desliga o Home Assistant se ja estiver ligado (para recarregar)
if pgrep -f "homeassistant --config" >/dev/null 2>&1; then
  pkill -f "homeassistant --config"; sleep 8
  ok "Home Assistant antigo desligado para recarregar"
fi

echo
echo "=============================================="
echo "  NO iPAD, abra no Safari:"
echo "      http://$IP:8123/local/index.html"
echo "=============================================="
echo "  TUDO PRONTO. Ligando o Home Assistant agora."
echo "  Espere uns 5 minutos e abra no Chrome:"
echo "      http://localhost:8123"
echo "  Nao feche o Termux."
echo "=============================================="
echo
termux-wake-lock 2>/dev/null
cd "$PASTA" && exec ./home-assistant-core.sh
