using Gee;
using MangoJuice.VkBasalt;

int main (string[] args) {
    try {
        string root = DirUtils.make_tmp ("mangojuice-shaders-test-XXXXXX");
        string shaders = Path.build_filename (root, "shaders");
        string pack = Path.build_filename (shaders, "Pack");
        File.new_for_path (pack).make_directory_with_parents (null);
        FileUtils.set_contents (Path.build_filename (shaders, "Root.fx"), "");
        FileUtils.set_contents (Path.build_filename (pack, "Effect.fx"), "");
        FileUtils.set_contents (Path.build_filename (pack, "readme.txt"), "");
        File.new_for_path (Path.build_filename (pack, "Linked.fx"))
            .make_symbolic_link (Path.build_filename (pack, "Effect.fx"), null);

        var names = ShaderSources.list_shader_names (shaders);
        string[] expected = { "Pack/Effect", "Pack/Linked", "Root" };
        if (names.size != expected.length) {
            stderr.printf ("FAIL: expected %d shaders, got %d\n", expected.length, names.size);
            return 1;
        }
        for (int i = 0; i < expected.length; i++) {
            if (names[i] != expected[i]) {
                stderr.printf ("FAIL: expected '%s' at index %d, got '%s'\n", expected[i], i, names[i]);
                return 1;
            }
        }

        var missing = ShaderSources.list_shader_names (Path.build_filename (root, "missing"));
        if (missing.size != 0) {
            stderr.printf ("FAIL: missing shaders folder should produce no names\n");
            return 1;
        }

        ShaderExtractor.remove_directory (root);
        print ("PASS: nested shader paths are discovered recursively\n");
        return 0;
    } catch (Error e) {
        stderr.printf ("FAIL: %s\n", e.message);
        return 1;
    }
}
