import Foundation

// Text adapters travel with the art. No game engine dependency in the editor.
nonisolated enum EngineImporters {
    static let files = [
        "README.txt": """
        Mirror Shade | Sprite pack

        Open preview.html after extracting the entire ZIP.
        manifest.json describes every frame on the exported side, in timeline order.
        Each PNG is stored once in its clip folder. Atlas coordinates start at the top left.
        A missing tag denotes an untagged frame. Hitbox rectangles and rig joints use
        normalized coordinates. Multiply by canvasWidth and canvasHeight for pixels.

        SpriteKit (iOS)
        Add Model.swift, ModelView.swift and View.swift to an iOS app target.
        Copy manifest.json and the frames folder into the app bundle root (keep folder structure).
        Open View.swift in Xcode and run the preview. MirrorShadeView(tag: "Walk")
        plays a named clip. With no tag the first frame's clip plays.
        For external files pass MirrorShadeView(folder: extractedFolderURL).
        The indigo preview background demonstrates transparency and is not in the PNGs.
        Atlas rectangles use x, y, frameWidth and frameHeight. All frames share one crop.
        Position each frame at offsetX, offsetY on the original canvas (top left).

        Godot 4
        Copy frames, manifest.json and mirror_shade.gd together into your project.
        Assign the result of preload("res://mirror_shade.gd").load_clips("res://")
        to AnimatedSprite2D.sprite_frames. Adjust both paths for a subdirectory.

        Unity
        Add MirrorShadeClip.cs to Assets. Pass the extracted folder path, tag and
        SpriteRenderer to StartCoroutine(MirrorShadeClip.Play(folder, tag, renderer)).
        Use a local filesystem folder. Import this helper only once per project.

        The adapters play frame images. Use manifest.json for gameplay and collision data.
        """,
        "Model.swift": """
        import Foundation

        struct SpritePack: Decodable {
            struct Entry: Decodable {
                let file, atlas: String
                let x, y: Int
                let tag: String?
                let fps: Double
                let loop, pingPong: Bool
            }
            let canvasWidth, canvasHeight, frameWidth, frameHeight, offsetX, offsetY: Int
            let frames: [Entry]
        }
        """,
        "ModelView.swift": """
        import SpriteKit
        import UIKit

        @MainActor
        enum MirrorShadeClip {
            static func load(folder: URL) throws -> SpritePack {
                let json = try Data(contentsOf: folder.appendingPathComponent("manifest.json"))
                return try JSONDecoder().decode(SpritePack.self, from: json)
            }

            static func action(folder: URL, tag: String?) throws -> SKAction? {
                let entries = try load(folder: folder).frames.filter { $0.tag == tag }
                guard let first = entries.first else { return nil }
                var frames = try entries.map { entry -> SKTexture in
                    let url = folder.appendingPathComponent(entry.file)
                    guard let image = UIImage(contentsOfFile: url.path)
                        ?? UIImage(contentsOfFile: folder.appendingPathComponent(url.lastPathComponent).path)
                    else { throw CocoaError(.fileReadCorruptFile) }
                    let texture = SKTexture(image: image)
                    texture.filteringMode = .nearest
                    return texture
                }
                if first.pingPong { frames += frames.dropFirst().dropLast().reversed() }
                let clip = SKAction.animate(with: frames, timePerFrame: 1 / max(1, first.fps))
                return first.loop ? SKAction.repeatForever(clip) : clip
            }

            static func scene(folder: URL, tag: String?) throws -> SKScene {
                let pack = try load(folder: folder)
                guard let first = pack.frames.first,
                      let clip = try action(folder: folder, tag: tag ?? first.tag)
                else { throw CocoaError(.fileReadCorruptFile) }
                let size = CGSize(width: pack.canvasWidth, height: pack.canvasHeight)
                let scene = SKScene(size: size)
                scene.scaleMode = .aspectFit
                scene.backgroundColor = .clear
                let node = SKSpriteNode()
                node.color = .clear
                node.size = CGSize(width: pack.frameWidth, height: pack.frameHeight)
                node.position = CGPoint(x: CGFloat(pack.offsetX) + node.size.width / 2,
                                        y: size.height - CGFloat(pack.offsetY) - node.size.height / 2)
                scene.addChild(node)
                node.run(clip)
                return scene
            }
        }
        """,
        "View.swift": """
        import SwiftUI
        import SpriteKit

        struct MirrorShadeView: View {
            var folder: URL? = Bundle.main.url(forResource: "manifest", withExtension: "json")?.deletingLastPathComponent()
            var tag: String? = nil
            @State private var scene: SKScene?
            @State private var failed = false

            var body: some View {
                Group {
                    if let scene {
                        SpriteView(scene: scene, options: [.allowsTransparency])
                    } else if failed {
                        Text("Check manifest.json, frame files and clip name.")
                    } else {
                        ProgressView()
                    }
                }
                .task(id: [folder?.path, tag]) {
                    do {
                        guard let folder else { throw CocoaError(.fileNoSuchFile) }
                        scene = try MirrorShadeClip.scene(folder: folder, tag: tag)
                        failed = false
                    } catch {
                        scene = nil
                        failed = true
                    }
                }
            }
        }

        #Preview {
            MirrorShadeView()
                .background(Color.indigo.gradient)
        }
        """,
        "mirror_shade.gd": """
        extends RefCounted

        static func load_clips(folder: String) -> SpriteFrames:
            var pack = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("manifest.json")))
            var clips = SpriteFrames.new()
            clips.clear_all()
            var groups = {}
            for entry in pack.frames:
                var key = entry.get("tag", "default")
                if not groups.has(key):
                    groups[key] = []
                groups[key].append(entry)
            for key in groups:
                var entries = groups[key]
                var first = entries[0]
                if not clips.has_animation(key):
                    clips.add_animation(key)
                clips.set_animation_speed(key, max(1.0, first.fps))
                clips.set_animation_loop(key, first.loop)
                for entry in entries:
                    clips.add_frame(key, load(folder.path_join(entry.file)))
                if first.pingPong:
                    for i in range(entries.size() - 2, 0, -1):
                        clips.add_frame(key, load(folder.path_join(entries[i].file)))
            return clips
        """,
        "MirrorShadeClip.cs": """
        using System;
        using System.IO;
        using System.Collections;
        using System.Collections.Generic;
        using UnityEngine;

        public static class MirrorShadeClip {
            [Serializable] public class Entry {
                public string file, tag;
                public float fps;
                public bool loop, pingPong;
            }
            [Serializable] public class Pack { public Entry[] frames; }

            public static IEnumerator Play(string folder, string tag, SpriteRenderer target) {
                var json = File.ReadAllText(Path.Combine(folder, "manifest.json"));
                var entries = Array.FindAll(JsonUtility.FromJson<Pack>(json).frames,
                    e => (e.tag ?? "") == (tag ?? ""));
                if (entries.Length == 0) yield break;
                var frames = new List<Sprite>();
                var textures = new List<Texture2D>();
                var first = entries[0];
                var delay = new WaitForSeconds(1f / Mathf.Max(1f, first.fps));
                try {
                    foreach (var e in entries) {
                        var tex = new Texture2D(2, 2);
                        textures.Add(tex);
                        if (!tex.LoadImage(File.ReadAllBytes(Path.Combine(folder, e.file)))) yield break;
                        frames.Add(Sprite.Create(tex, new Rect(0,0,tex.width,tex.height), new Vector2(.5f,.5f)));
                    }
                    do {
                        foreach (var frame in frames) {
                            if (!target) yield break;
                            target.sprite = frame;
                            yield return delay;
                        }
                        if (first.pingPong) {
                            for (int i = frames.Count - 2; i > 0; --i) {
                                if (!target) yield break;
                                target.sprite = frames[i];
                                yield return delay;
                            }
                        }
                    } while (first.loop);
                    while (target && frames.Contains(target.sprite)) yield return null;
                } finally {
                    foreach (var frame in frames) UnityEngine.Object.Destroy(frame);
                    foreach (var tex in textures) UnityEngine.Object.Destroy(tex);
                }
            }
        }
        """,
    ]
}
