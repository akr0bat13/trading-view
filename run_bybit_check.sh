#!/usr/bin/env bash
# Read-only check of PUBLIC Bybit v5 endpoints (no API key, no account, no orders) for XAUUSDT / XAGUSDT.
# Run in a normal Mac terminal (not in a sandbox): bash run_bybit_check.sh
# Output: ./bybit-check-out/*.json and SUMMARY.txt. Send back the whole folder (or SUMMARY.txt + instruments-*.json).
set -u
OUT=bybit-check-out; mkdir -p "$OUT"
B=https://api.bybit.com/v5/market
get() { curl -sS -m 30 "$1" -o "$2" || echo "FAILED $1" >> "$OUT/SUMMARY.txt"; }
: > "$OUT/SUMMARY.txt"
echo "run at $(date -u +%FT%TZ)" >> "$OUT/SUMMARY.txt"
NOW=$(($(date +%s)*1000))
for S in XAUUSDT XAGUSDT; do
  get "$B/instruments-info?category=linear&symbol=$S" "$OUT/instruments-$S.json"
  get "$B/tickers?category=linear&symbol=$S"           "$OUT/ticker-$S.json"
  get "$B/orderbook?category=linear&symbol=$S&limit=25" "$OUT/orderbook-$S.json"
  get "$B/risk-limit?category=linear&symbol=$S"        "$OUT/risk-limit-$S.json"
  get "$B/funding/history?category=linear&symbol=$S&limit=200" "$OUT/funding-latest-$S.json"
  for IV in M W D 240 60 15; do   # monthly first: the last row of M is the oldest candle = history start
    get "$B/kline?category=linear&symbol=$S&interval=$IV&start=946684800000&end=$NOW&limit=1000" "$OUT/kline-$S-$IV.json"
  done
  get "$B/mark-price-kline?category=linear&symbol=$S&interval=D&start=946684800000&end=$NOW&limit=1000" "$OUT/markkline-$S-D.json"
  get "$B/index-price-kline?category=linear&symbol=$S&interval=D&start=946684800000&end=$NOW&limit=1000" "$OUT/indexkline-$S-D.json"
done
python3 - <<'PY' >> "$OUT/SUMMARY.txt"
import json, datetime as dt, glob, os
def ts(ms): return dt.datetime.fromtimestamp(int(ms)/1000, dt.timezone.utc).isoformat()
for s in ("XAUUSDT","XAGUSDT"):
    print("=====", s)
    try:
        d = json.load(open(f"bybit-check-out/instruments-{s}.json"))
        print("retCode", d.get("retCode"), d.get("retMsg"))
        for it in d.get("result", {}).get("list", []):
            for k in ("symbol","contractType","status","baseCoin","quoteCoin","settleCoin","launchTime","fundingInterval","priceScale","leverageFilter","priceFilter","lotSizeFilter","upperFundingRate","lowerFundingRate","symbolType","isPreListing"):
                print(" ", k, "=", it.get(k))
    except Exception as e: print("instruments: ", e)
    for iv in ("M","W","D","240","60","15"):
        try:
            d = json.load(open(f"bybit-check-out/kline-{s}-{iv}.json")); rows = d["result"]["list"]
            print(f"kline {iv}: retCode={d['retCode']} rows={len(rows)}" + (f" oldest={ts(rows[-1][0])} newest={ts(rows[0][0])} fields={len(rows[0])}" if rows else ""))
        except Exception as e: print("kline", iv, e)
    for name in (f"funding-latest-{s}", f"markkline-{s}-D", f"indexkline-{s}-D"):
        try:
            d = json.load(open(f"bybit-check-out/{name}.json")); rows = d["result"]["list"]
            print(name, "retCode", d["retCode"], "rows", len(rows), (rows[0], rows[-1]) if rows else "")
        except Exception as e: print(name, e)
    try:
        ob = json.load(open(f"bybit-check-out/orderbook-{s}.json"))["result"]; print("top of book", ob["b"][0], ob["a"][0])
    except Exception as e: print("orderbook", e)
PY
cat "$OUT/SUMMARY.txt"
echo
echo "Fees are not public. Open Bybit web: Derivatives > Fee rates (or Account > fee rate) for XAUUSDT/XAGUSDT, copy the Maker/Taker numbers and the date shown, and send a screenshot or the two numbers."
