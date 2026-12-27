/* vkbasalt/shader_sources.vala // License: GPL-3.0+ */
using Gee;

namespace MangoJuice.VkBasalt {

public class ShaderSource : GLib.Object {
    public string url { get; set; }
    public string path { get; set; }
    public bool recommended { get; set; }
    public bool enabled { get; set; }
    public uint64 modified { get; set; }

    public ShaderSource (string url, string path, bool recommended, uint64 modified = 0) {
        this.url = url;
        this.path = path;
        this.recommended = recommended;
        this.modified = modified;
    }
}

public class ShaderSources : GLib.Object {

    public const string RECOMMENDED_URL = "https://github.com/radiolamp/mangojuice/releases/download/1.0.0/MangoJuice_ReShade.v1.zip";
    public const string RECOMMENDED_MARKER = ".mangojuice-recommended-pack";
    public const string CUSTOM_MARKER = ".mangojuice-source-url";
    public const string ENABLED_MARKER = ".mangojuice-enabled";

    public static string download_root () {
        if (Environment.get_variable ("FLATPAK_ID") != null) {
            string data_home = Environment.get_variable ("HOST_XDG_DATA_HOME") ?? "";
            if (data_home == "") {
                data_home = Path.build_filename (Environment.get_home_dir (), ".local", "share");
            }
            return Path.build_filename (data_home, "mangojuice", "reshade");
        }
        return Path.build_filename (Environment.get_user_data_dir (), "mangojuice", "reshade");
    }

    public static string combined_root () {
        return Path.build_filename (download_root (), ".combined");
    }

    public static string normalize_path (string? path) {
        if (path == null) return "";
        string result = path.strip ();
        while (result.length > 1 && result.has_suffix ("/")) {
            result = result.substring (0, result.length - 1);
        }
        return result;
    }

    public static void mark_source (string install_path, string url) throws Error {
        string marker = url == RECOMMENDED_URL ? RECOMMENDED_MARKER : CUSTOM_MARKER;
        FileUtils.set_contents (Path.build_filename (install_path, marker), url);
    }

    public static bool is_enabled (string path) {
        return FileUtils.test (Path.build_filename (path, ENABLED_MARKER), FileTest.IS_REGULAR);
    }

    public static void set_enabled (string path, bool enabled) throws Error {
        string marker_path = Path.build_filename (path, ENABLED_MARKER);
        if (enabled) {
            FileUtils.set_contents (marker_path, "1");
        } else if (FileUtils.test (marker_path, FileTest.EXISTS)) {
            File.new_for_path (marker_path).delete (null);
        }
    }

    public static void clear_enabled () {
        foreach (var source in list_installed ()) {
            if (!source.enabled) continue;
            try {
                set_enabled (source.path, false);
            } catch (Error e) {
                warning ("Failed to disable shader source %s: %s", source.path, e.message);
            }
        }
        string combined = combined_root ();
        if (FileUtils.test (combined, FileTest.EXISTS)) {
            try {
                ShaderExtractor.remove_directory (combined);
            } catch (Error e) {
                warning ("Failed to remove combined shader directory: %s", e.message);
            }
        }
    }

    public static ArrayList<ShaderSource> rebuild_combined () throws Error {
        var enabled = new ArrayList<ShaderSource> ();
        foreach (var source in list_installed ()) {
            if (source.enabled) enabled.add (source);
        }
        string combined = combined_root ();
        if (FileUtils.test (combined, FileTest.EXISTS)) {
            ShaderExtractor.remove_directory (combined);
        }
        if (enabled.size == 0) return enabled;
        string shaders = Path.build_filename (combined, "shaders");
        string textures = Path.build_filename (combined, "textures");
        ensure_dir (shaders);
        ensure_dir (textures);
        foreach (var source in enabled) {
            merge_tree (Path.build_filename (source.path, "shaders"), shaders);
            merge_tree (Path.build_filename (source.path, "textures"), textures);
        }
        return enabled;
    }

    static void ensure_dir (string path) throws Error {
        if (FileUtils.test (path, FileTest.IS_DIR)) return;
        File.new_for_path (path).make_directory_with_parents (null);
    }

    public static ArrayList<string> list_shader_names (string shaders_root) {
        var names = new ArrayList<string> ();
        if (FileUtils.test (shaders_root, FileTest.IS_DIR)) {
            collect_shader_names (File.new_for_path (shaders_root), "", names);
            names.sort ((a, b) => a.collate (b));
        }
        return names;
    }

    static void collect_shader_names (File directory, string relative_dir, ArrayList<string> names) {
        try {
            FileEnumerator enumerator = directory.enumerate_children (
                "standard::name,standard::type",
                FileQueryInfoFlags.NOFOLLOW_SYMLINKS,
                null
            );
            FileInfo? file_info;
            while ((file_info = enumerator.next_file (null)) != null) {
                string filename = file_info.get_name ();
                string relative_path = relative_dir == ""
                    ? filename
                    : Path.build_filename (relative_dir, filename);
                File child = directory.get_child (filename);
                if (file_info.get_file_type () == FileType.DIRECTORY) {
                    collect_shader_names (child, relative_path, names);
                } else if (filename.has_suffix (".fx")
                           && FileUtils.test (child.get_path (), FileTest.IS_REGULAR)) {
                    string name = relative_path.substring (0, relative_path.length - 3);
                    if (!names.contains (name)) {
                        names.add (name);
                    }
                }
            }
        } catch (Error e) {
            warning ("Failed to read shaders folder: %s", e.message);
        }
    }

    static void merge_tree (string source_path, string target_path) throws Error {
        if (!FileUtils.test (source_path, FileTest.IS_DIR)) return;
        ensure_dir (target_path);
        FileEnumerator enumerator = File.new_for_path (source_path).enumerate_children (
            "standard::name,standard::type",
            FileQueryInfoFlags.NOFOLLOW_SYMLINKS,
            null
        );
        FileInfo? info;
        while ((info = enumerator.next_file (null)) != null) {
            string name = info.get_name ();
            string source_child = Path.build_filename (source_path, name);
            string target_child = Path.build_filename (target_path, name);
            if (info.get_file_type () == FileType.DIRECTORY) {
                merge_tree (source_child, target_child);
            } else if (info.get_file_type () == FileType.REGULAR
                && !FileUtils.test (target_child, FileTest.EXISTS)) {
                File.new_for_path (target_child).make_symbolic_link (source_child, null);
            }
        }
    }

    public static ArrayList<ShaderSource> list_installed (string? active_path = null) {
        var found = new ArrayList<ShaderSource> ();
        string root = download_root ();
        if (!FileUtils.test (root, FileTest.IS_DIR)) return found;
        string active = normalize_path (active_path);
        try {
            FileEnumerator enumerator = File.new_for_path (root).enumerate_children (
                "standard::name,standard::type," + FileAttribute.TIME_MODIFIED,
                FileQueryInfoFlags.NOFOLLOW_SYMLINKS,
                null
            );
            FileInfo? info;
            while ((info = enumerator.next_file (null)) != null) {
                if (info.get_file_type () != FileType.DIRECTORY) continue;
                string path = Path.build_filename (root, info.get_name ());
                var source = read_source (path);
                if (source == null) continue;
                source.modified = info.get_attribute_uint64 (FileAttribute.TIME_MODIFIED);
                found.add (source);
            }
        } catch (Error e) {
            warning ("Failed to read downloaded shader sources: %s", e.message);
            return found;
        }

        found.sort ((a, b) => {
            bool a_active = active != "" && normalize_path (a.path) == active;
            bool b_active = active != "" && normalize_path (b.path) == active;
            if (a_active != b_active) return a_active ? -1 : 1;
            if (a.modified != b.modified) return a.modified > b.modified ? -1 : 1;
            return a.path.collate (b.path);
        });

        var result = new ArrayList<ShaderSource> ();
        var seen_urls = new HashMap<string, bool> ();
        foreach (var source in found) {
            if (seen_urls.has_key (source.url)) continue;
            seen_urls[source.url] = true;
            result.add (source);
        }
        return result;
    }

    public static void remove_duplicate_sources (string url, string keep_path) {
        string root = download_root ();
        if (!FileUtils.test (root, FileTest.IS_DIR)) return;
        string normalized_keep = normalize_path (keep_path);
        try {
            FileEnumerator enumerator = File.new_for_path (root).enumerate_children (
                "standard::name,standard::type",
                FileQueryInfoFlags.NOFOLLOW_SYMLINKS,
                null
            );
            FileInfo? info;
            while ((info = enumerator.next_file (null)) != null) {
                if (info.get_file_type () != FileType.DIRECTORY) continue;
                string path = Path.build_filename (root, info.get_name ());
                if (normalize_path (path) == normalized_keep) continue;
                var source = read_source (path);
                if (source == null || source.url != url) continue;
                try {
                    ShaderExtractor.remove_directory (path);
                } catch (Error e) {
                    warning ("Failed to remove duplicate shader source %s: %s", path, e.message);
                }
            }
        } catch (Error e) {
            warning ("Failed to scan downloaded shader sources: %s", e.message);
        }
    }

    public static string source_name (string url) {
        string clean = url.strip ();
        int scheme = clean.index_of ("://");
        if (scheme >= 0) clean = clean.substring (scheme + 3);
        int fragment = clean.index_of_char ('#');
        if (fragment >= 0) clean = clean.substring (0, fragment);
        int query = clean.index_of_char ('?');
        if (query >= 0) clean = clean.substring (0, query);
        while (clean.has_suffix ("/")) {
            clean = clean.substring (0, clean.length - 1);
        }
        string[] parts = clean.split ("/");
        if (parts.length == 0 || parts[0] == "") return url;

        string host = parts[0].down ();
        if ((host == "github.com" || host == "gitlab.com" || host == "codeberg.org" || host == "bitbucket.org")
            && parts.length >= 3 && parts[1] != "" && parts[2] != "") {
            string repo = parts[2];
            if (repo.has_suffix (".git")) {
                repo = repo.substring (0, repo.length - 4);
            }
            return "%s/%s".printf (parts[1], repo);
        }

        string name = parts[parts.length - 1];
        string[] suffixes = { ".tar.gz", ".tar.xz", ".tar.bz2", ".tgz", ".zip", ".tar", ".gz" };
        foreach (string suffix in suffixes) {
            if (name.down ().has_suffix (suffix) && name.length > suffix.length) {
                name = name.substring (0, name.length - suffix.length);
                break;
            }
        }
        return name != "" ? "%s/%s".printf (parts[0], name) : url;
    }

    static ShaderSource? read_source (string path) {
        ShaderSource? source = null;
        string? custom_url = read_marker (Path.build_filename (path, CUSTOM_MARKER));
        if (custom_url != null && custom_url != "") {
            source = new ShaderSource (custom_url, path, false);
        } else {
            string? recommended_url = read_marker (Path.build_filename (path, RECOMMENDED_MARKER));
            if (recommended_url != null) {
                if (recommended_url == "") recommended_url = RECOMMENDED_URL;
                source = new ShaderSource (recommended_url, path, true);
            }
        }
        if (source != null) source.enabled = is_enabled (path);
        return source;
    }

    static string? read_marker (string marker_path) {
        if (!FileUtils.test (marker_path, FileTest.IS_REGULAR)) return null;
        try {
            string contents;
            if (FileUtils.get_contents (marker_path, out contents)) {
                return contents.strip ();
            }
        } catch (Error e) {
            warning ("Failed to read shader source marker %s: %s", marker_path, e.message);
        }
        return null;
    }
}

}
