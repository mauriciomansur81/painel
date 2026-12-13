#!/data/data/com.termux/files/usr/bin/bash
# Libera espaco no S9 sem apagar a configuracao do Home Assistant
# Uso: curl -sL mauriciomansur81.github.io/painel/limpar.sh | bash

PASTA="$HOME/HomeAssistant-Termux"
CONFIG="$PASTA/haconfig"
livre() { df -h "$HOME" 2>/dev/null | awk 'NR==2{print $4}'; }

echo "=============================================="
echo "  Liberando espaco (a configuracao fica salva)"
echo "=============================================="
echo "  Espaco livre antes: $(livre)"

# 1. Desliga o Home Assistant para ele parar de gravar
if pgrep -f "homeassistant --config" >/dev/null 2>&1; then
  pkill -f "homeassistant --config"; sleep 8
  pkill -9 -f "homeassistant --config" 2>/dev/null
  echo "  OK: Home Assistant desligado"
fi

# 2. Mostra o que esta ocupando espaco
echo
echo "  Tamanhos encontrados:"
for d in "$CONFIG/home-assistant_v2.db" "$CONFIG/home-assistant.log" "$CONFIG" "$HOME/.udocker" "$HOME/.cache" "$PREFIX"; do
  [ -e "$d" ] && echo "    $(du -sh "$d" 2>/dev/null | cut -f1)  $d"
done

# 3. Apaga so o historico e os registros (recria sozinho). NAO apaga .storage
rm -f "$CONFIG"/home-assistant_v2.db "$CONFIG"/home-assistant_v2.db-wal "$CONFIG"/home-assistant_v2.db-shm
rm -f "$CONFIG"/home-assistant.log "$CONFIG"/home-assistant.log.* "$CONFIG"/*.log.fault
rm -rf "$HOME/.cache/pip" "$HOME/.udocker/tmp"/* 2>/dev/null
apt-get clean >/dev/null 2>&1
echo
echo "  OK: historico, registros e caches apagados"

# 4. Limita o historico e os registros daqui para frente
CFGY="$CONFIG/configuration.yaml"
if [ -f "$CFGY" ] && ! grep -q "^recorder:" "$CFGY"; then
  cat >> "$CFGY" <<'YAML'

# Painel do iPad: historico curto para nao encher o celular
recorder:
  purge_keep_days: 2
  commit_interval: 30
YAML
  echo "  OK: historico limitado a 2 dias"
fi
if [ -f "$CFGY" ] && ! grep -q "^logger:" "$CFGY"; then
  cat >> "$CFGY" <<'YAML'

logger:
  default: error
YAML
  echo "  OK: registros reduzidos"
fi

[ -d "$CONFIG/.storage" ] && echo "  OK: configuracao (.storage) intacta"
echo
echo "=============================================="
echo "  Espaco livre agora: $(livre)"
echo "  Mande um print desta tela para o Claude."
echo "  O Home Assistant esta DESLIGADO por enquanto."
echo "=============================================="
