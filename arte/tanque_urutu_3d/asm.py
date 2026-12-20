import bpy, math
AQUI="C:/Users/alisson/OpenBot/Agents/agent-b58fe2a6-3bb5-43a5-b071-697c3d44b785/tank3d/"
bpy.ops.wm.open_mainfile(filepath=AQUI+"vc.blend")
for o in list(bpy.data.objects):
    if o.name in ("arma_d.001","arma_e.001","chassi","torre.001"): bpy.data.objects.remove(o)
bpy.data.objects["casco"].name="chassi"
aco=bpy.data.materials.new("tank_aco_azul"); aco.use_nodes=True
b=aco.node_tree.nodes["Principled BSDF"]; b.inputs["Base Color"].default_value=(0.035,0.055,0.11,1); b.inputs["Metallic"].default_value=0.5; b.inputs["Roughness"].default_value=0.55
for o in bpy.data.objects:
    if o.type=="MESH":
        for i,m in enumerate(o.data.materials):
            if m and m.name.startswith("tripo"): o.data.materials[i]=aco
for o in bpy.data.objects:
    if o.type=="MESH" and o.name.startswith(("roda_","elo")) or o.name in ("chassi","torre","arma_e","arma_d"): pass
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=AQUI+"tanque_urutu.glb",export_format="GLB",export_image_format="JPEG",export_vertex_color="MATERIAL",export_all_vertex_colors=False,export_yup=True,export_apply=False)
print("EXPORT OK",[ (o.name,o.parent.name if o.parent else None) for o in bpy.data.objects])
