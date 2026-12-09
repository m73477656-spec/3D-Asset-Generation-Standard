# Blender 4.2+
# Minimal end-to-end example generator for the 3D Asset Generation Standard.
# Replace create_demo_asset() with the geometry/material pipeline for your asset.

import argparse
import json
import sys
import traceback
from datetime import datetime, timezone
from pathlib import Path

import bpy


def parse_launcher_arguments():
    if "--" not in sys.argv:
        raise RuntimeError(
            "Launcher arguments are missing. Run Blender with arguments after --."
        )

    extra_args = sys.argv[sys.argv.index("--") + 1:]
    parser = argparse.ArgumentParser()
    parser.add_argument("--project-root", required=True)
    parser.add_argument("--output-dir", required=True)
    parser.add_argument("--status-file", required=True)
    return parser.parse_args(extra_args)


def write_status(status_file: Path, status: str, artifacts=None, message=""):
    status_file.parent.mkdir(parents=True, exist_ok=True)
    payload = {
        "status": status,
        "generator_version": "0.1.0-template",
        "created_at": datetime.now(timezone.utc).isoformat(),
        "artifacts": [str(Path(p).resolve()) for p in (artifacts or [])],
        "message": message,
    }
    temporary_file = status_file.with_suffix(status_file.suffix + ".tmp")
    temporary_file.write_text(
        json.dumps(payload, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )
    temporary_file.replace(status_file)


def create_demo_asset():
    """Create a simple placeholder object to prove the launcher contract works."""
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)

    bpy.ops.mesh.primitive_cube_add(size=2.0, location=(0.0, 0.0, 1.0))
    obj = bpy.context.object
    obj.name = "DemoAsset"

    material = bpy.data.materials.new(name="DemoAsset_Material")
    material.diffuse_color = (0.18, 0.42, 0.72, 1.0)
    material.use_nodes = True

    principled = material.node_tree.nodes.get("Principled BSDF")
    if principled:
        principled.inputs["Base Color"].default_value = (0.18, 0.42, 0.72, 1.0)
        principled.inputs["Roughness"].default_value = 0.65

    obj.data.materials.append(material)
    return [obj]


def main():
    args = parse_launcher_arguments()
    project_root = Path(args.project_root).resolve()
    output_dir = Path(args.output_dir).resolve()
    status_file = Path(args.status_file).resolve()

    if bpy.app.version < (4, 2, 0):
        raise RuntimeError(
            "Blender 4.2 or newer is required. "
            f"Current version: {bpy.app.version_string}"
        )

    if not project_root.is_dir():
        raise RuntimeError(f"Project root does not exist: {project_root}")

    output_dir.mkdir(parents=True, exist_ok=True)
    create_demo_asset()

    blend_file = output_dir / "demo_asset.blend"
    glb_file = output_dir / "demo_asset.glb"

    bpy.ops.wm.save_as_mainfile(filepath=str(blend_file))

    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=str(glb_file),
        export_format="GLB",
        use_selection=True,
    )

    artifacts = [blend_file, glb_file]
    for artifact in artifacts:
        if not artifact.is_file() or artifact.stat().st_size == 0:
            raise RuntimeError(f"Expected output was not created: {artifact}")

    write_status(
        status_file,
        "success",
        artifacts=artifacts,
        message="Demo asset generated successfully.",
    )
    print("GENERATION_SUCCESS")
    return 0


if __name__ == "__main__":
    status_path = None
    try:
        # Parse once so errors occurring after argument parsing can be reported.
        launcher_args = parse_launcher_arguments()
        status_path = Path(launcher_args.status_file).resolve()
        result = main()
        sys.exit(result)
    except Exception as exc:
        traceback.print_exc()
        if status_path is not None:
            try:
                write_status(status_path, "failed", message=str(exc))
            except Exception:
                traceback.print_exc()
        sys.exit(1)
