#!/bin/zsh
base="$HOME/Library/Application Support/OpenLawyer"
T=$(ls "$base"/*.token 2>/dev/null | head -1)
[[ -z "$T" ]] && T=$(find "$HOME/Library/Application Support" -maxdepth 2 -iname "*token*" -type f 2>/dev/null | head -5)
echo "candidates:"; echo "$T"
first=$(echo "$T" | head -1)
TK=$(cat "$first" 2>/dev/null)
echo "token len: ${#TK}"
IP=$(ifconfig | grep "inet 192" | grep -v 169.254 | awk '{print $2}' | tr '\n' ' ')
echo "LAN ips: $IP"
