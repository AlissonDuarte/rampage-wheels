"""Testa a chave da App Store Connect antes de compilar. Nunca mostra os valores."""
import base64, json, os, re, subprocess, sys, tempfile, time, urllib.error, urllib.parse, urllib.request


def erro(msg):
    print("::error::" + msg)
    sys.exit(1)


def limpo(nome):
    bruto = os.environ.get(nome, "")
    v = "".join(bruto.split())
    print("::add-mask::" + v)
    if v != bruto:
        print(f"::warning::{nome} tinha espaco ou quebra de linha; removido.")
    return v


key_id = limpo("ASC_KEY_ID")
issuer = limpo("ASC_ISSUER_ID")
team = limpo("APPLE_TEAM_ID")

problemas = []
if not re.fullmatch(r"[A-Z0-9]{10}", key_id):
    problemas.append("ASC_KEY_ID deve ter 10 letras/numeros (coluna Key ID da chave)")
if not re.fullmatch(r"[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}", issuer):
    problemas.append("ASC_ISSUER_ID deve ser o Issuer ID, no formato 00000000-0000-0000-0000-000000000000")
if not re.fullmatch(r"[A-Z0-9]{10}", team):
    problemas.append("APPLE_TEAM_ID deve ter 10 letras/numeros")

# o .p8 pode vir em base64 (o esperado) ou como texto puro
p8 = os.environ.get("ASC_KEY_P8", "").strip()
if "BEGIN PRIVATE KEY" not in p8:
    try:
        p8 = base64.b64decode("".join(p8.split()), validate=True).decode()
    except Exception:
        p8 = ""
if "BEGIN PRIVATE KEY" not in p8 or "END PRIVATE KEY" not in p8:
    problemas.append("ASC_KEY_P8 nao e o arquivo .p8 completo em base64")
if problemas:
    erro(" | ".join(problemas))


def b64(b):
    return base64.urlsafe_b64encode(b).rstrip(b"=").decode()


agora = int(time.time())
corpo = ".".join(b64(json.dumps(x).encode()) for x in (
    {"alg": "ES256", "kid": key_id, "typ": "JWT"},
    {"iss": issuer, "iat": agora, "exp": agora + 600, "aud": "appstoreconnect-v1"}))

with tempfile.TemporaryDirectory() as d:
    chave = os.path.join(d, "k.p8")
    with open(chave, "w", newline="\n") as f:
        f.write(p8.replace("\r", "").strip() + "\n")
    r = subprocess.run(["openssl", "dgst", "-sha256", "-sign", chave], input=corpo.encode(), capture_output=True)
if r.returncode:
    erro("ASC_KEY_P8 nao e uma chave valida (arquivo incompleto ou corrompido)")

# assinatura DER -> r||s, como o JWT exige
der = r.stdout
i = 2 if der[1] < 0x80 else 2 + (der[1] & 0x7F)
partes = []
for _ in range(2):
    n = der[i + 1]
    partes.append(der[i + 2:i + 2 + n].lstrip(b"\0").rjust(32, b"\0"))
    i += 2 + n
token = corpo + "." + b64(b"".join(partes))

bundle = os.environ["IOS_BUNDLE_ID"]
url = "https://api.appstoreconnect.apple.com/v1/apps?" + urllib.parse.urlencode({"filter[bundleId]": bundle})
try:
    req = urllib.request.Request(url, headers={"Authorization": "Bearer " + token})
    apps = json.load(urllib.request.urlopen(req, timeout=30))["data"]
except urllib.error.HTTPError as e:
    if e.code == 401:
        erro("A Apple recusou a chave (401): ASC_KEY_ID, ASC_ISSUER_ID e ASC_KEY_P8 precisam ser da MESMA "
             "chave de equipe (Team Key), ainda ativa. Chave individual nao serve.")
    erro(f"A Apple respondeu {e.code}: confira o papel da chave (Admin) e se ha contrato pendente na conta.")

if not any(a["attributes"]["bundleId"] == bundle for a in apps):
    erro(f"A chave funciona, mas nao existe app com o pacote {bundle}: crie em App Store Connect > Apps > + > New App.")
print("Chave da Apple OK e app encontrado.")

p8_b64 = base64.b64encode(p8.encode()).decode()
print("::add-mask::" + p8_b64)  # o log deste repositorio e publico
with open(os.environ["GITHUB_ENV"], "a") as f:
    f.write(f"ASC_KEY_ID={key_id}\nASC_ISSUER_ID={issuer}\nAPPLE_TEAM_ID={team}\n")
    f.write("ASC_KEY_P8_LIMPA=" + p8_b64 + "\n")
