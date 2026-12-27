using Gtk;
using Gee;

namespace MangoJuice.UI {
    public class ShortcutRecorder : GLib.Object {
        public string shortcut { get; set; default = ""; }
    }
}

namespace MangoJuice.Config {
    // Minimal State surface needed to compile the real config Saver for tests.
    public class State : GLib.Object {
        public string[] battery_config_vars = {};
        public string[] cpu_config_vars = {};
        public string[] git_config_vars = {};
        public string[] gpu_config_vars = {};
        public string[] inform_config_vars = {};
        public string[] memory_config_vars = {};
        public string[] options_config_vars = {};
        public string[] other_extra_config_vars = {};
        public string[] system_config_vars = {};
        public string[] wine_config_vars = {};
        public Switch[] battery_switches = {};
        public Switch[] cpu_switches = {};
        public Switch[] git_switches = {};
        public Switch[] gpu_switches = {};
        public Switch[] inform_switches = {};
        public Switch[] memory_switches = {};
        public Switch[] options_switches = {};
        public Switch[] other_extra_switches = {};
        public Switch[] system_switches = {};
        public Switch[] wine_switches = {};
        public Scale af;
        public Scale alpha_scale;
        public Scale autostart_scale;
        public Scale borders_scale;
        public Scale colums_scale;
        public Scale duracion_scale;
        public Scale font_size_scale;
        public Scale font_size_secondary_scale;
        public Scale fps_sampling_period_scale;
        public Scale interval_scale;
        public Scale offset_x_scale;
        public Scale offset_y_scale;
        public Scale picmip;
        public Entry blacklist_entry;
        public Entry cpu_load_value_entry_1;
        public Entry cpu_load_value_entry_2;
        public Entry cpu_text_entry;
        public Entry custom_command_entry;
        public Entry custom_logs_path_entry;
        public Entry custom_text_center_entry;
        public Entry fps_value_entry_1;
        public Entry fps_value_entry_2;
        public Entry gpu_entry;
        public Entry gpu_load_value_entry_1;
        public Entry gpu_load_value_entry_2;
        public Entry gpu_text_entry;
        public Entry toggle_hud_entry;
        public Switch custom_switch;
        public Button font_button;
        public ColorDialogButton background_color_button;
        public ColorDialogButton battery_color_button;
        public ColorDialogButton cpu_color_button;
        public ColorDialogButton cpu_load_color_button_1;
        public ColorDialogButton cpu_load_color_button_2;
        public ColorDialogButton cpu_load_color_button_3;
        public ColorDialogButton engine_color_button;
        public ColorDialogButton fps_color_button_1;
        public ColorDialogButton fps_color_button_2;
        public ColorDialogButton fps_color_button_3;
        public ColorDialogButton frametime_color_button;
        public ColorDialogButton gpu_color_button;
        public ColorDialogButton gpu_load_color_button_1;
        public ColorDialogButton gpu_load_color_button_2;
        public ColorDialogButton gpu_load_color_button_3;
        public ColorDialogButton horizontal_separator_color_button;
        public ColorDialogButton media_player_color_button;
        public ColorDialogButton network_color_button;
        public ColorDialogButton ram_color_button;
        public ColorDialogButton text_color_button;
        public ColorDialogButton vram_color_button;
        public ColorDialogButton wine_color_button;
        public DropDown filter_dropdown;
        public DropDown fps_limit_method;
        public DropDown gpu_dropdown;
        public DropDown opengl_dropdown;
        public DropDown position_dropdown;
        public DropDown vulkan_dropdown;
        public ArrayList<DropDown> media_format_dropdowns;
        public MangoJuice.UI.ShortcutRecorder logs_key_recorder;
        public MangoJuice.UI.ShortcutRecorder toggle_fps_limit_recorder;
        public MangoJuice.UI.ShortcutRecorder toggle_hud_key_recorder;
        public string fps_limits = "";
        public bool custom_order_changed = false;
        public string get_opengl_config_value (string value) { return value; }
        public string get_vulkan_config_value (string value) { return value; }
        public ArrayList<string> find_fonts () { return new ArrayList<string> (); }
        public string find_font_path_by_name (string name, ArrayList<string> fonts) { return ""; }
        public string rgba_to_hex (Gdk.RGBA color) { return ""; }
    }
}

void run_main_loop_for (uint milliseconds) {
    var loop = new MainLoop ();
    Timeout.add (milliseconds, () => {
        loop.quit ();
        return false;
    });
    loop.run ();
}

int main (string[] args) {
    try {
        string config_home = DirUtils.make_tmp ("mangojuice-saver-test-XXXXXX");
        var paths = new MangoJuice.Config.Paths (config_home);
        if (!paths.mangohud_dir.query_exists ()) {
            paths.mangohud_dir.make_directory_with_parents ();
        }
        FileUtils.set_contents (paths.mangohud_conf.get_path (), "existing=keep\n");

        var saver = new MangoJuice.Config.Saver (paths);
        saver.update_pci_dev_in_file ("first");
        Thread.usleep (10000);
        saver.update_pci_dev_in_file ("second");
        run_main_loop_for (150);

        string content;
        FileUtils.get_contents (paths.mangohud_conf.get_path (), out content);
        if (!content.contains ("pci_dev=second") || !content.contains ("existing=keep")) {
            stderr.printf ("FAIL: rapid updates were not flushed: %s\n", content);
            return 1;
        }

        saver.update_pci_dev_in_file ("third");
        run_main_loop_for (150);
        FileUtils.get_contents (paths.mangohud_conf.get_path (), out content);
        if (!content.contains ("pci_dev=third")) {
            stderr.printf ("FAIL: update after a flush was not scheduled: %s\n", content);
            return 1;
        }

        print ("PASS: debounced config flush writes the latest value\n");
        return 0;
    } catch (Error e) {
        stderr.printf ("FAIL: %s\n", e.message);
        return 1;
    }
}
