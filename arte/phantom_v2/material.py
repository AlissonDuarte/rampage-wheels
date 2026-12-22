"""python -P arte/phantom_v2/material.py  (na raiz do repo, depois do montar.py)
Deixa os dois Phantom texturizados so com albedo e emissivo. O mapa de metal/rugosidade original e quase um espelho
(rugosidade ~0,11) e, somado ao relevo assado, fazia pontos brancos espalhados pela lataria. Rugosidade e metal ficam
fixos, e saem do .glb os mapas orm/relevo e as tangentes (menos memoria no celular)."""
import json, os, struct
RUG, METAL = .52, .12
for nome in ("phantom_night_city", "phantom_police"):
    p = f"jogo/modelos/{nome}.glb"; b = open(p, "rb").read(); n = struct.unpack_from("<I", b, 12)[0]
    j = json.loads(b[20:20 + n]); dados = b[28 + n:]
    for m in j["materials"]:
        m.pop("normalTexture", None); pbr = m["pbrMetallicRoughness"]; pbr.pop("metallicRoughnessTexture", None)
        pbr["metallicFactor"], pbr["roughnessFactor"] = METAL, RUG
    for me in j["meshes"]:
        for pr in me["primitives"]: pr["attributes"].pop("TANGENT", None)
    # reindexa so o que ainda e usado
    refs = [d for m in j["materials"] for d in (m.get("emissiveTexture"), m["pbrMetallicRoughness"].get("baseColorTexture")) if d]
    tex = sorted({d["index"] for d in refs})
    for d in refs: d["index"] = tex.index(d["index"])
    j["textures"] = [j["textures"][i] for i in tex]; img = sorted({t["source"] for t in j["textures"]})
    for t in j["textures"]: t["source"] = img.index(t["source"])
    j["images"] = [j["images"][i] for i in img]
    prims = [pr for me in j["meshes"] for pr in me["primitives"]]; ac = sorted({i for pr in prims for i in [pr["indices"], *pr["attributes"].values()]})
    for pr in prims:
        pr["indices"] = ac.index(pr["indices"]); pr["attributes"] = {k: ac.index(v) for k, v in pr["attributes"].items()}
    j["accessors"] = [j["accessors"][i] for i in ac]
    donos = j["accessors"] + j["images"]; bv = sorted({d["bufferView"] for d in donos}); novo, vistas = bytearray(), []
    for i in bv:
        v = j["bufferViews"][i]; a = v.get("byteOffset", 0); novo += b"\0" * (-len(novo) % 4); vistas.append({**v, "byteOffset": len(novo)}); novo += dados[a:a + v["byteLength"]]
    for d in donos: d["bufferView"] = bv.index(d["bufferView"])
    novo += b"\0" * (-len(novo) % 4); j["bufferViews"] = vistas; j["buffers"] = [{"byteLength": len(novo)}]
    t = json.dumps(j, separators=(",", ":")).encode(); t += b" " * (-len(t) % 4)
    open(p, "wb").write(struct.pack("<4sII", b"glTF", 2, 28 + len(t) + len(novo)) + struct.pack("<I4s", len(t), b"JSON") + t + struct.pack("<I4s", len(novo), b"BIN\0") + novo)
    for m in ("orm.jpg", "relevo.png"):
        for s in ("", ".import"):
            if os.path.exists(f"jogo/modelos/{nome}_{m}{s}"): os.remove(f"jogo/modelos/{nome}_{m}{s}")
    print(nome, len(b), "->", os.path.getsize(p))
