/* vkbasalt/shader_extractor.vala // License: GPL-3.0+ */
using Gee;

namespace MangoJuice.VkBasalt {

public class ShaderExtractor : GLib.Object {

    const int ARCHIVE_BLOCK_SIZE = 10240;
    const string[] IMAGE_EXTENSIONS = { ".png", ".jpg", ".jpeg", ".dds", ".bmp" };

    public static string extract (string archive_path, string install_root) throws Error {
        var archive_file = File.new_for_path (archive_path);
        var archive_parent = archive_file.get_parent ();
        if (archive_parent == null) {
            throw new IOError.FAILED ("Invalid archive path");
        }

        string unpacked_path = Path.build_filename (archive_parent.get_path (), "unpacked");
        if (FileUtils.test (unpacked_path, FileTest.EXISTS)) {
            remove_directory (unpacked_path);
        }
        ensure_directory (unpacked_path);

        unpack_archive (archive_path, unpacked_path);

        var all_dirs = new ArrayList<string> ();
        var all_files = new ArrayList<string> ();
        collect_entries (unpacked_path, "", all_dirs, all_files);

        var fx_files = new ArrayList<string> ();
        foreach (string path in all_files) {
            if (!is_junk (path) && path.down ().has_suffix (".fx")) {
                fx_files.add (path);
            }
        }
        if (fx_files.size == 0) {
            throw new IOError.FAILED ("This archive contains no .fx shader files. Download a shader pack, not application source code.");
        }

        var install_file = File.new_for_path (install_root);
        if (!FileUtils.test (install_root, FileTest.IS_DIR)) {
            install_file.make_directory_with_parents (null);
        }
        string dest_path = Path.build_filename (install_root, GLib.Uuid.string_random ());
        ensure_directory (dest_path);

        string? shaders_path = find_shaders_directory (all_dirs, fx_files);
        if (shaders_path != null) {
            copy_tree (full_path (unpacked_path, shaders_path), Path.build_filename (dest_path, "shaders"));
            string? textures_path = find_textures (parent_of (shaders_path), all_dirs, all_files);
            if (textures_path == null) {
                textures_path = find_textures ("", all_dirs, all_files);
            }
            if (textures_path != null) {
                copy_tree (full_path (unpacked_path, textures_path), Path.build_filename (dest_path, "textures"));
            }
        } else {
            string source_path = find_fallback_source (fx_files);
            if (source_path == "") {
                ensure_directory (Path.build_filename (dest_path, "shaders"));
                copy_root_shaders (unpacked_path, Path.build_filename (dest_path, "shaders"));
            } else {
                copy_tree (full_path (unpacked_path, source_path), Path.build_filename (dest_path, "shaders"));
            }
            string? textures_path = find_textures ("", all_dirs, all_files);
            if (textures_path != null) {
                copy_tree (full_path (unpacked_path, textures_path), Path.build_filename (dest_path, "textures"));
            }
        }

        return dest_path;
    }

    public static void remove_directory (string path) throws Error {
        bool is_symlink = FileUtils.test (path, FileTest.IS_SYMLINK);
        if (!is_symlink && !FileUtils.test (path, FileTest.EXISTS)) return;
        var dir = File.new_for_path (path);
        if (is_symlink || !FileUtils.test (path, FileTest.IS_DIR)) {
            dir.delete (null);
            return;
        }
        FileEnumerator enumerator = dir.enumerate_children (
            "standard::name,standard::type",
            FileQueryInfoFlags.NOFOLLOW_SYMLINKS,
            null
        );
        FileInfo? info;
        while ((info = enumerator.next_file (null)) != null) {
            remove_directory (Path.build_filename (path, info.get_name ()));
        }
        dir.delete (null);
    }

    static void ensure_directory (string path) throws Error {
        if (FileUtils.test (path, FileTest.IS_DIR)) return;
        File.new_for_path (path).make_directory_with_parents (null);
    }

    static bool is_zip_archive (string path) {
        try {
            var stream = File.new_for_path (path).read (null);
            uint8[] header = new uint8[4];
            ssize_t read = stream.read (header, null);
            try {
                stream.close (null);
            } catch (Error e) {
                warning ("Failed to close archive: %s", e.message);
            }
            return read >= 2 && header[0] == 0x50 && header[1] == 0x4b;
        } catch (Error e) {
            return false;
        }
    }

    static void unpack_archive (string archive_path, string target_root) throws Error {
        bool zip_archive = is_zip_archive (archive_path);
        var reader = new Archive.Read ();
        reader.support_filter_all ();
        reader.support_format_all ();
        var open_result = reader.open_filename (archive_path, ARCHIVE_BLOCK_SIZE);
        if (open_result != Archive.Result.OK) {
            throw new IOError.FAILED (reader.error_string ());
        }
        try {
            unowned Archive.Entry entry;
            Archive.Result result;
            uint8[] buffer = new uint8[32768];
            while ((result = reader.next_header (out entry)) == Archive.Result.OK) {
                string entry_name = entry.pathname ();
                Archive.FileType entry_type = entry.filetype ();
                if (entry_type != Archive.FileType.IFREG
                    && entry_type != Archive.FileType.IFDIR
                    && entry_type != Archive.FileType.IFLNK) {
                    throw new IOError.FAILED ("Unsafe archive member");
                }
                string relative_path = normalize_entry_path (entry_name);
                if (relative_path == "") continue;
                string target_path = Path.build_filename (target_root, relative_path);

                if (entry_type == Archive.FileType.IFDIR) {
                    ensure_directory (target_path);
                    continue;
                }
                if (entry_type == Archive.FileType.IFLNK) {
                    if (!zip_archive) {
                        throw new IOError.FAILED ("Unsafe archive member");
                    }
                    ensure_directory (Path.get_dirname (target_path));
                    FileUtils.set_contents (target_path, entry.symlink ());
                    continue;
                }

                ensure_directory (Path.get_dirname (target_path));
                var output = File.new_for_path (target_path).create (
                    FileCreateFlags.REPLACE_DESTINATION,
                    null
                );
                try {
                    while (true) {
                        ssize_t read_size = reader.read_data (buffer);
                        if (read_size < 0) {
                            throw new IOError.FAILED (reader.error_string ());
                        }
                        if (read_size == 0) break;
                        uint8[] chunk = buffer[0:read_size];
                        output.write (chunk, null);
                    }
                } finally {
                    try {
                        output.close (null);
                    } catch (Error e) {
                        warning ("Failed to close extracted file: %s", e.message);
                    }
                }
            }
            if (result != Archive.Result.EOF) {
                throw new IOError.FAILED (reader.error_string ());
            }
        } finally {
            reader.close ();
        }
    }

    static string normalize_entry_path (string name) throws Error {
        if (name.has_prefix ("/")) {
            throw new IOError.FAILED ("Unsafe archive path");
        }
        var normalized = new StringBuilder ();
        foreach (string part in name.split ("/")) {
            if (part == "" || part == ".") continue;
            if (part == "..") {
                throw new IOError.FAILED ("Unsafe archive path");
            }
            if (normalized.len > 0) normalized.append_c ('/');
            normalized.append (part);
        }
        return normalized.str;
    }

    static void collect_entries (string root_path, string relative_dir, ArrayList<string> dirs, ArrayList<string> files) throws Error {
        string current_path = relative_dir == "" ? root_path : Path.build_filename (root_path, relative_dir);
        FileEnumerator enumerator = File.new_for_path (current_path).enumerate_children (
            "standard::name,standard::type",
            FileQueryInfoFlags.NOFOLLOW_SYMLINKS,
            null
        );
        FileInfo? info;
        while ((info = enumerator.next_file (null)) != null) {
            string name = info.get_name ();
            string relative_path = relative_dir == "" ? name : relative_dir + "/" + name;
            FileType file_type = info.get_file_type ();
            if (file_type == FileType.DIRECTORY) {
                dirs.add (relative_path);
                collect_entries (root_path, relative_path, dirs, files);
            } else if (file_type == FileType.REGULAR) {
                files.add (relative_path);
            }
        }
    }

    static string? find_shaders_directory (ArrayList<string> all_dirs, ArrayList<string> fx_files) {
        bool found = false;
        int best_score = 0;
        int best_depth = 0;
        string best_path = "";
        foreach (string path in all_dirs) {
            if (is_junk (path) || basename_of (path).down () != "shaders") continue;
            int total = count_fx (path, fx_files);
            if (total == 0) continue;
            int direct = 0;
            foreach (string fx in fx_files) {
                if (parent_of (fx) == path) direct++;
            }
            int score = total + direct * 100;
            if (has_texture_sibling (path, all_dirs)) score += 10000;
            if (basename_of (parent_of (path)).down ().contains ("working")) score += 100000;
            int depth = path_depth (path);
            if (is_better_candidate (score, depth, path, found, best_score, best_depth, best_path)) {
                found = true;
                best_score = score;
                best_depth = depth;
                best_path = path;
            }
        }
        return found ? best_path : null;
    }

    static string find_fallback_source (ArrayList<string> fx_files) {
        var parents = new ArrayList<string> ();
        foreach (string fx in fx_files) {
            string parent = parent_of (fx);
            if (!parents.contains (parent)) parents.add (parent);
        }
        bool found = false;
        int best_score = 0;
        int best_depth = 0;
        string best_path = "";
        foreach (string parent in parents) {
            int direct = 0;
            foreach (string fx in fx_files) {
                if (parent_of (fx) == parent) direct++;
            }
            int score = direct * 100 + count_fx (parent, fx_files);
            int depth = path_depth (parent);
            if (is_better_candidate (score, depth, parent, found, best_score, best_depth, best_path)) {
                found = true;
                best_score = score;
                best_depth = depth;
                best_path = parent;
            }
        }
        return best_path;
    }

    static string? find_textures (string root_path, ArrayList<string> all_dirs, ArrayList<string> all_files) {
        bool found = false;
        int best_images = 0;
        int best_depth = 0;
        string best_path = "";
        foreach (string path in all_dirs) {
            if (!is_descendant (path, root_path)) continue;
            if (is_junk (relative_to (root_path, path))) continue;
            string name = basename_of (path).down ();
            if (name != "textures" && name != "texture") continue;
            int images = image_count (path, all_files);
            int depth = path_depth (path);
            if (is_better_candidate (images, depth, path, found, best_images, best_depth, best_path)) {
                found = true;
                best_images = images;
                best_depth = depth;
                best_path = path;
            }
        }
        return found ? best_path : null;
    }

    static bool has_texture_sibling (string shaders_path, ArrayList<string> all_dirs) {
        string parent = parent_of (shaders_path);
        foreach (string path in all_dirs) {
            if (parent_of (path) != parent) continue;
            string name = basename_of (path).down ();
            if (name == "textures" || name == "texture") return true;
        }
        return false;
    }

    static bool is_better_candidate (
        int score, int depth, string path,
        bool found, int best_score, int best_depth, string best_path
    ) {
        if (!found) return true;
        if (score != best_score) return score > best_score;
        if (depth != best_depth) return depth < best_depth;
        return path.collate (best_path) < 0;
    }

    static int count_fx (string root_path, ArrayList<string> fx_files) {
        int count = 0;
        foreach (string fx in fx_files) {
            if (is_same_or_descendant (fx, root_path)) count++;
        }
        return count;
    }

    static int image_count (string directory_path, ArrayList<string> all_files) {
        int count = 0;
        foreach (string path in all_files) {
            if (!is_descendant (path, directory_path)) continue;
            string name = basename_of (path).down ();
            foreach (string extension in IMAGE_EXTENSIONS) {
                if (name.has_suffix (extension)) {
                    count++;
                    break;
                }
            }
        }
        return count;
    }

    static bool is_image_name (string name) {
        string lower = name.down ();
        foreach (string extension in IMAGE_EXTENSIONS) {
            if (lower.has_suffix (extension)) return true;
        }
        return false;
    }

    static void copy_root_shaders (string source_root, string destination_root) throws Error {
        FileEnumerator enumerator = File.new_for_path (source_root).enumerate_children (
            "standard::name,standard::type",
            FileQueryInfoFlags.NOFOLLOW_SYMLINKS,
            null
        );
        FileInfo? info;
        while ((info = enumerator.next_file (null)) != null) {
            string name = info.get_name ();
            string source_path = Path.build_filename (source_root, name);
            FileType file_type = info.get_file_type ();
            if (file_type == FileType.DIRECTORY) {
                string lower = name.down ();
                if (lower == "textures" || lower == "texture") continue;
                copy_tree (source_path, Path.build_filename (destination_root, name));
            } else if (file_type == FileType.REGULAR) {
                if (is_image_name (name)) continue;
                copy_file (source_path, Path.build_filename (destination_root, name));
            }
        }
    }

    static void copy_tree (string source_path, string destination_path) throws Error {
        ensure_directory (destination_path);
        FileEnumerator enumerator = File.new_for_path (source_path).enumerate_children (
            "standard::name,standard::type",
            FileQueryInfoFlags.NOFOLLOW_SYMLINKS,
            null
        );
        FileInfo? info;
        while ((info = enumerator.next_file (null)) != null) {
            string name = info.get_name ();
            string child_source = Path.build_filename (source_path, name);
            string child_destination = Path.build_filename (destination_path, name);
            FileType file_type = info.get_file_type ();
            if (file_type == FileType.DIRECTORY) {
                copy_tree (child_source, child_destination);
            } else if (file_type == FileType.REGULAR) {
                copy_file (child_source, child_destination);
            }
        }
    }

    static void copy_file (string source_path, string destination_path) throws Error {
        File.new_for_path (source_path).copy (
            File.new_for_path (destination_path),
            FileCopyFlags.OVERWRITE,
            null,
            null
        );
    }

    static bool is_junk (string relative_path) {
        foreach (string part in relative_path.split ("/")) {
            if (part == "__MACOSX" || part.has_prefix (".")) return true;
        }
        return false;
    }

    static bool is_same_or_descendant (string path, string root_path) {
        if (root_path == "") return true;
        return path == root_path || path.has_prefix (root_path + "/");
    }

    static bool is_descendant (string path, string root_path) {
        if (root_path == "") return path != "";
        return path.has_prefix (root_path + "/");
    }

    static string relative_to (string root_path, string path) {
        if (root_path == "") return path;
        if (path == root_path) return "";
        string prefix = root_path + "/";
        if (path.has_prefix (prefix)) return path.substring (prefix.length);
        return path;
    }

    static string parent_of (string path) {
        int slash = path.last_index_of_char ('/');
        return slash < 0 ? "" : path.substring (0, slash);
    }

    static string basename_of (string path) {
        int slash = path.last_index_of_char ('/');
        return slash < 0 ? path : path.substring (slash + 1);
    }

    static int path_depth (string path) {
        if (path == "") return 0;
        return path.split ("/").length;
    }

    static string full_path (string root_path, string relative_path) {
        return relative_path == "" ? root_path : Path.build_filename (root_path, relative_path);
    }
}

}
