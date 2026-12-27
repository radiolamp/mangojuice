/* vkbasalt/other_box.vala // License: GPL-3.0+ */
using Gtk;
using Gee;
using MangoJuice.UI;

namespace MangoJuice.VkBasalt {

delegate void ShaderDialogRefresh ();

public class OtherBox : Box {

    const int MAX_WIDTH_CHARS = 6;
    const int WIDTH_CHARS = 4;
    const int FLOW_BOX_MARGIN = 12;
    const int FLOW_BOX_ROW_SPACING = 12;
    const int FLOW_BOX_COLUMN_SPACING = 6;
    const int MAIN_BOX_SPACING = 6;

    public ArrayList<Scale> scales { get; set; }
    public ArrayList<Entry> entries { get; set; }
    public ArrayList<Label> scale_labels { get; set; }
    public ArrayList<Switch> switches { get; set; }
    public ArrayList<Label> labels { get; set; }
    public ArrayList<Label> switch_descriptions { get; set; }
    public ArrayList<Box> switch_rows { get; set; }
    public ArrayList<Switch> reshade_switches { get; set; }
    public ArrayList<Label> reshade_labels { get; set; }
    public ArrayList<Box> reshade_rows { get; set; }
    MangoJuice.UI.SearchController? search_controller;
    bool search_enabled = false;
    public Button vkbasalt_global_button { get; set; }
    public bool vkbasalt_global_enabled { get; set; }
    public ShortcutRecorder hotkey_recorder;
    public string reshade_texture_path { get; set; }
    public string reshade_folders_path { get; set; }
    public string reshade_include_path { get; set; }
    public Loader.LoadResult load_result { get; set; }
    public Gee.ArrayList<string> reshade_shaders { get; set; }
    public Button reshade_button;
    public Button reshade_clear_button;
    public MangoJuice.Config.Paths paths { get; private set; }
    public MangoJuice.System.TestRunner test_runner { get; private set; }
    public Saver saver { get; private set; }
    public Loader vk_loader { get; private set; }
    HashMap<string, ArrayList<Scale>> switch_scale_map;
    HashMap<string, ArrayList<Entry>> switch_entry_map;
    HashMap<string, ArrayList<Button>> switch_reset_map;

    Box reshade_header_box;
    Box reshade_content_box;
    ArrayList<ShaderSource> active_shader_sources;
    FlowBox main_flow_box;
    bool is_loading = false;

    public OtherBox (MangoJuice.Config.Paths paths, MangoJuice.System.TestRunner test_runner) {
        Object (orientation: Orientation.VERTICAL, spacing: 12);
        this.paths = paths;
        this.test_runner = test_runner;
        this.saver = new Saver (paths);
        this.vk_loader = new Loader (paths);
        scales = new ArrayList<Scale> ();
        entries = new ArrayList<Entry> ();
        scale_labels = new ArrayList<Label> ();
        switches = new ArrayList<Switch> ();
        labels = new ArrayList<Label> ();
        switch_descriptions = new ArrayList<Label> ();
        switch_rows = new ArrayList<Box> ();
        reshade_switches = new ArrayList<Switch> ();
        reshade_labels = new ArrayList<Label> ();
        reshade_rows = new ArrayList<Box> ();
        reshade_shaders = new Gee.ArrayList<string> ();
        switch_scale_map = new HashMap<string, ArrayList<Scale>> ();
        switch_entry_map = new HashMap<string, ArrayList<Entry>> ();
        switch_reset_map = new HashMap<string, ArrayList<Button>> ();

        reshade_header_box = null;
        reshade_content_box = null;
        active_shader_sources = new ArrayList<ShaderSource> ();
        main_flow_box = null;

        string[] config_vars = { "cas", "dls", "fxaa", "smaa", "lut" };
        string[] label_texts = { "CAS", "DLS", "FXAA", "SMAA", "LUT" };
        string[] label_texts_2 = {
            _("Contrast Adaptive Sharpening"),
            _("Denoised Luma Sharpening"),
            _("Fast Approximate Anti-Aliasing"),
            _("Subpixel Morphological Antialiasing"),
            _("Color LookUp Table")
        };
        create_switches_and_labels (this, "vkBasalt", switches, labels, config_vars, label_texts, label_texts_2);
        foreach (var switch_widget in switches) {
            switch_widget.state_set.connect ((state) => {
                if (!is_loading) {
                    saver.save_states (this);
                    restart_vkcube ();
                }
                update_scale_entry_reset_state (switch_widget);
                return false;
            });
        }

        main_flow_box = new FlowBox ();
        main_flow_box.set_homogeneous (true);
        main_flow_box.set_margin_end (FLOW_BOX_MARGIN);
        main_flow_box.set_selection_mode (SelectionMode.NONE);
        main_flow_box.set_max_children_per_line (2);
        this.append (main_flow_box);

        create_scale_with_entry (main_flow_box, "CAS Sharpness", -1.0, 1.0, 0.01, 0.0, "%.2f", "cas");
        create_scale_with_entry (main_flow_box, "DLS Sharpness", 0.0, 1.0, 0.01, 0.5, "%.2f", "dls");
        create_scale_with_entry (main_flow_box, "FXAA Quality Subpix", 0.0, 1.0, 0.01, 0.75, "%.2f", "fxaa");
        create_scale_with_entry (main_flow_box, "DLS Denoise", 0.0, 1.0, 0.01, 0.17, "%.2f", "dls");
        create_scale_with_entry (main_flow_box, "FXAA Edge Threshold", 0.0, 0.333, 0.01, 0.125, "%.3f", "fxaa");
        create_scale_with_entry (main_flow_box, "FXAA Threshold Min", 0.0, 0.0833, 0.001, 0.0833, "%.4f", "fxaa");
        create_scale_with_entry (main_flow_box, "SMAA Threshold", 0.0, 0.5, 0.01, 0.05, "%.2f", "smaa");
        create_scale_with_entry (main_flow_box, "SMAA Max Search Steps", 0, 112, 1, 8, "%d", "smaa");
        create_scale_with_entry (main_flow_box, "SMAA Max Steps Diag", 0, 20, 1, 0, "%d", "smaa");
        create_scale_with_entry (main_flow_box, "SMAA Corner Rounding", 0, 100, 1, 25, "%d", "smaa");

        reshade_content_box = new Box (Orientation.VERTICAL, 0);
        this.append (reshade_content_box);

        var buttons_flow_box = new FlowBox ();
        buttons_flow_box.set_homogeneous (true);
        buttons_flow_box.set_margin_top (FLOW_BOX_MARGIN);
        buttons_flow_box.set_margin_end (FLOW_BOX_MARGIN);
        buttons_flow_box.set_margin_start (FLOW_BOX_MARGIN);
        buttons_flow_box.set_margin_bottom (FLOW_BOX_MARGIN);
        buttons_flow_box.set_selection_mode (SelectionMode.NONE);
        buttons_flow_box.set_max_children_per_line (3);
        buttons_flow_box.set_min_children_per_line (1);

        vkbasalt_global_button = new Button.with_label (_("Global vkBasalt"));
        buttons_flow_box.append (vkbasalt_global_button);

        hotkey_recorder = new ShortcutRecorder () {
            tooltip_text = _("Click to record vkBasalt toggle shortcut"),
            hexpand = true,
            shortcut = "Home"
        };

        var key_controller = new Gtk.EventControllerKey ();
        key_controller.key_pressed.connect ((keyval, keycode, state) => {
            if (hotkey_recorder.is_recording) {
                return hotkey_recorder.handle_key_event_with_code (keyval, 0, state);
            }
            return false;
        });
        hotkey_recorder.add_controller (key_controller);

        hotkey_recorder.shortcut_changed.connect ((shortcut_value) => {
            if (!is_loading) {
                saver.save_states (this);
            }
        });

        buttons_flow_box.append (hotkey_recorder);

        var reshade_container = new Box (Orientation.HORIZONTAL, 0);
        reshade_container.add_css_class ("linked");

        var reshade_label = new Label (_("Select ReShade folder"));
        reshade_label.set_ellipsize (Pango.EllipsizeMode.END);
        reshade_label.set_max_width_chars (20);
        reshade_label.set_hexpand (true);
        reshade_label.set_halign (Align.CENTER);

        reshade_button = new Button ();
        reshade_button.set_child (reshade_label);
        reshade_button.set_tooltip_text (_("Choose an existing ReShade folder. Only its path is used; files stay where they are."));
        reshade_button.clicked.connect (on_reshade_button_clicked);
        reshade_container.append (reshade_button);
#if HAVE_SOUP
        var download_button = new Button.from_icon_name ("folder-download-symbolic");
        download_button.set_tooltip_text (_("Download a shader pack and apply it"));
        download_button.update_property (Gtk.AccessibleProperty.LABEL, _("Download shader pack"), -1);
        download_button.clicked.connect (show_shader_download);
        reshade_container.append (download_button);
#endif

        reshade_clear_button = new Button.from_icon_name ("edit-clear-symbolic");
        reshade_clear_button.set_tooltip_text (_("Unselect the ReShade folder. Downloaded files are not deleted."));
        reshade_clear_button.update_property (Gtk.AccessibleProperty.LABEL, _("Unselect ReShade folder"), -1);
        reshade_clear_button.set_visible (false);
        reshade_clear_button.clicked.connect (on_reshade_clear_button_clicked);

        reshade_container.append (reshade_clear_button);

        buttons_flow_box.append (reshade_container);

        this.append (buttons_flow_box);

        vkbasalt_global_button.clicked.connect (on_vkbasalt_global_button_clicked);

        check_vkbasalt_global_status ();

        is_loading = true;
        load_result = vk_loader.load_states (this);
        is_loading = false;

        foreach (var switch_widget in switches) {
            update_scale_entry_reset_state (switch_widget);
        }

        string loaded_path = ShaderSources.normalize_path (load_result.reshade_folders_path);
        if (loaded_path != "") {
            if (loaded_path == ShaderSources.normalize_path (ShaderSources.combined_root ())) {
                apply_enabled_sources (false, false);
            } else {
                var managed_source = find_installed_source (loaded_path);
                if (managed_source != null) {
                    try {
                        ShaderSources.set_enabled (managed_source.path, true);
                    } catch (Error e) {
                        warning ("Failed to enable shader source: %s", e.message);
                    }
                    apply_enabled_sources (false, false);
                } else {
                    set_reshade_button_text (load_result.reshade_folders_path);
                    reshade_folders_path = load_result.reshade_folders_path;
                    reshade_texture_path = load_result.reshade_texture_path;
                    reshade_include_path = load_result.reshade_include_path;
                    update_reshade_section ();
                }
            }
        }
    }

    ShaderSource? find_installed_source (string path) {
        string target = ShaderSources.normalize_path (path);
        foreach (var source in ShaderSources.list_installed ()) {
            if (ShaderSources.normalize_path (source.path) == target) {
                return source;
            }
        }
        return null;
    }

    string shader_source_name (ShaderSource source) {
        return source.recommended
            ? "MangoJuice ReShade v1"
            : ShaderSources.source_name (source.url);
    }

    public Gee.List<Label> reshade_descriptions = new ArrayList<Label> ();

    FlowBox create_reshade_flow_box () {
        var flow_box = new FlowBox ();
        flow_box.set_homogeneous (true);
        flow_box.set_row_spacing (FLOW_BOX_ROW_SPACING);
        flow_box.set_column_spacing (FLOW_BOX_COLUMN_SPACING);
        flow_box.set_margin_top (4);
        flow_box.set_margin_bottom (FLOW_BOX_MARGIN);
        flow_box.set_margin_start (FLOW_BOX_MARGIN);
        flow_box.set_margin_end (FLOW_BOX_MARGIN);
        flow_box.set_selection_mode (SelectionMode.NONE);
        flow_box.set_max_children_per_line (5);
        return flow_box;
    }

    void append_reshade_shader_row (
        FlowBox flow_box, string shader_name,
        HashMap<string, string> shader_descriptions
    ) {
        var row_box = new Box (Orientation.HORIZONTAL, MAIN_BOX_SPACING);
        row_box.set_hexpand (true);
        row_box.set_valign (Align.CENTER);

        var switch_widget = new Switch ();
        switch_widget.set_valign (Align.CENTER);
        switch_widget.set_name ("reshade_" + shader_name);
        reshade_switches.add (switch_widget);
        reshade_rows.add (row_box);
        var text_box = new Box (Orientation.VERTICAL, 0);
        text_box.set_valign (Align.CENTER);
        text_box.set_halign (Align.START);
        text_box.set_size_request (160, -1);
        string display_name = shader_name.replace (".fx", "");
        var label1 = new Label (null);
        label1.set_halign (Align.START);
        label1.set_hexpand (false);
        label1.set_ellipsize (Pango.EllipsizeMode.END);
        label1.set_max_width_chars (20);
        label1.set_markup ("<b>%s</b>".printf (display_name));
        reshade_labels.add (label1);
        var label2 = new Label (null);
        label2.set_halign (Align.START);
        label2.set_hexpand (false);
        label2.add_css_class ("dim-label");
        label2.set_ellipsize (Pango.EllipsizeMode.END);
        label2.set_max_width_chars (20);

        string normalized_name = display_name.down ();
        string description = shader_descriptions.has_key (normalized_name)
            ? shader_descriptions[normalized_name]
            : _("Shaders");

        label2.set_markup ("<span size='small'>%s</span>".printf (description));
        reshade_descriptions.add (label2);
        string tooltip_text = shader_descriptions.has_key (normalized_name)
            ? "%s: %s".printf (display_name, shader_descriptions[normalized_name])
            : display_name;

        label1.set_tooltip_text (tooltip_text);
        label2.set_tooltip_text (tooltip_text);
        text_box.set_tooltip_text (tooltip_text);
        text_box.append (label1);
        text_box.append (label2);
        row_box.append (switch_widget);
        row_box.append (text_box);
        flow_box.insert (row_box, -1);

        switch_widget.state_set.connect ((state) => {
            if (!is_loading) {
                saver.save_states (this);
                restart_vkcube ();
            }
            return false;
        });
    }

    void add_reshade_source_group (
        string source_title, string details,
        ArrayList<string> shader_names,
        HashMap<string, string> shader_descriptions
    ) {
        var source_label = new Label (source_title);
        source_label.add_css_class ("heading");
        source_label.set_halign (Align.START);
        source_label.set_hexpand (true);
        source_label.set_ellipsize (Pango.EllipsizeMode.END);
        source_label.set_margin_top (FLOW_BOX_MARGIN);
        source_label.set_margin_start (FLOW_BOX_MARGIN);
        source_label.set_margin_end (FLOW_BOX_MARGIN);
        source_label.set_tooltip_text (details);
        reshade_content_box.append (source_label);

        var flow_box = create_reshade_flow_box ();
        foreach (string shader_name in shader_names) {
            append_reshade_shader_row (flow_box, shader_name, shader_descriptions);
        }
        reshade_content_box.append (flow_box);
    }

    void clear_reshade_content () {
        Gtk.Widget? child;
        while ((child = reshade_content_box.get_first_child ()) != null) {
            reshade_content_box.remove (child);
        }
    }

    void populate_reshade_flow_box () {
        reshade_switches.clear ();
        reshade_labels.clear ();
        reshade_descriptions.clear ();
        reshade_rows.clear ();
        clear_reshade_content ();

        var shader_descriptions = new Gee.HashMap<string, string> ();

        shader_descriptions["adaptivesharpen"] = _("Adaptive sharpening that adjusts based on local content");
        shader_descriptions["border"] = _("Add customizable borders around the image");
        shader_descriptions["curves"] = _("RGB curve correction for precise contrast control");
        shader_descriptions["daltonize"] = _("Color blindness correction (protanopia, deuteranopia, tritanopia)");
        shader_descriptions["defring"] = _("Chromatic aberration correction through channel offset");
        shader_descriptions["liftgammagain"] = _("Professional shadow, midtone, and highlight correction");
        shader_descriptions["lumasharpen"] = _("Luminance-based sharpening without color artifacts");
        shader_descriptions["monochrome"] = _("Black and white conversion with film presets");
        shader_descriptions["sepia"] = _("Vintage sepia effect with tint control");
        shader_descriptions["tonemap"] = _("HDR tone mapping for SDR conversion");
        shader_descriptions["vignette"] = _("Progressive edge darkening for artistic effect");
        shader_descriptions["colourfulness"] = _("Intelligent zonal saturation enhancement");
        shader_descriptions["4xbrz"] = _("Specialized upscaling for pixelated retro images");
        shader_descriptions["cartoon"] = _("Cartoon effect through edge detection");
        shader_descriptions["clarity"] = _("Local unsharp mask with integrated denoising");
        shader_descriptions["colormatrix"] = _("Color transformation using matrix manipulation");
        shader_descriptions["comic"] = _("Comic book style effect with enhanced edges and color posterization");
        shader_descriptions["dpx"] = _("Cinematic DPX grading process emulation");
        shader_descriptions["filmgrain"] = _("Procedural film grain with Gaussian noise control");
        shader_descriptions["nostalgia"] = _("Color reduction to retro palettes with dithering");
        shader_descriptions["smartsharp"] = _("Intelligent depth-based sharpening with bilateral filtering");
        shader_descriptions["smartvibrance"] = _("Advanced vibrance algorithm with intelligent saturation control");
        shader_descriptions["technicolor"] = _("Vintage Technicolor process simulation");
        shader_descriptions["technicolor2"] = _("Enhanced Technicolor effect with additional controls");
        shader_descriptions["crt"] = _("Complete CRT monitor simulation with scanlines, curvature, and aperture mask");
        shader_descriptions["fakehdr"] = _("HDR simulation with multi-scale bloom and halo effects");

        if (active_shader_sources.size > 0) {
            var shader_owner = new HashMap<string, string> ();
            foreach (string shader_name in reshade_shaders) {
                foreach (var source in active_shader_sources) {
                    string shader_path = Path.build_filename (source.path, "shaders", shader_name + ".fx");
                    if (FileUtils.test (shader_path, FileTest.IS_REGULAR)) {
                        shader_owner[shader_name] = source.path;
                        break;
                    }
                }
            }
            foreach (var source in active_shader_sources) {
                var source_shaders = new ArrayList<string> ();
                foreach (string shader_name in reshade_shaders) {
                    if (shader_owner.has_key (shader_name) && shader_owner[shader_name] == source.path) {
                        source_shaders.add (shader_name);
                    }
                }
                if (source_shaders.size == 0) continue;
                string details = source.recommended ? source.path : source.url;
                add_reshade_source_group (shader_source_name (source), details, source_shaders, shader_descriptions);
            }
            var leftovers = new ArrayList<string> ();
            foreach (string shader_name in reshade_shaders) {
                if (!shader_owner.has_key (shader_name)) leftovers.add (shader_name);
            }
            if (leftovers.size > 0) {
                string path = ShaderSources.normalize_path (reshade_folders_path);
                add_reshade_source_group (path, path, leftovers, shader_descriptions);
            }
        } else {
            string path = ShaderSources.normalize_path (reshade_folders_path);
            add_reshade_source_group (path, path, reshade_shaders, shader_descriptions);
        }

        is_loading = true;
        vk_loader.apply_reshade_states (this, load_result.reshade_states);
        is_loading = false;
    }

    void on_reshade_clear_button_clicked () {
        set_reshade_button_text (_("Select ReShade folder"));
        reshade_folders_path = "";
        reshade_texture_path = "";
        reshade_include_path = "";
        reshade_shaders.clear ();
        active_shader_sources.clear ();
        ShaderSources.clear_enabled ();
        hide_reshade_section ();

        if (!is_loading) {
            saver.save_states (this);
        }

        if (search_enabled) {
            register_search_items ();
        }
    }

    public void enable_search (MangoJuice.UI.SearchController search) {
        search_controller = search;
        search_enabled = true;
        register_search_items ();
    }

    void register_search_items () {
        if (!search_enabled || search_controller == null) {
            return;
        }

        search_controller.clear_page ("other_box");

        for (int i = 0; i < switches.size; i++) {
            var switch_widget = switches[i];
            string title = i < labels.size ? labels[i].get_text () : _ ("vkBasalt");
            string description = i < switch_descriptions.size ? switch_descriptions[i].get_text () : "";
            Gtk.Widget highlight = switch_widget;
            if (i < switch_rows.size) {
                highlight = switch_rows[i];
            }
            search_controller.add_setting ("other_box", "vkBasalt", title, description,
                                           new string[] { switch_widget.get_name () },
                                           switch_widget, highlight);
        }

        for (int i = 0; i < scales.size; i++) {
            string title = i < scale_labels.size ? scale_labels[i].get_text () : _ ("vkBasalt");
            search_controller.add_setting ("other_box", "vkBasalt", title,
                                           _ ("vkBasalt setting"),
                                           new string[] {},
                                           scales[i], scales[i]);
        }

        for (int i = 0; i < reshade_switches.size; i++) {
            var switch_widget = reshade_switches[i];
            string title = i < reshade_labels.size ? reshade_labels[i].get_text () : _ ("ReShade shader");
            string description = i < reshade_descriptions.size ? reshade_descriptions[i].get_text () : _ ("ReShade shader");
            Gtk.Widget highlight = switch_widget;
            if (i < reshade_rows.size) {
                highlight = reshade_rows[i];
            }
            search_controller.add_setting ("other_box", _ ("ReShade Shaders"), title, description,
                                           new string[] { switch_widget.get_name () },
                                           switch_widget, highlight);
        }

        search_controller.add_setting ("other_box", "vkBasalt", _ ("Global vkBasalt"),
                                       _ ("Enable vkBasalt globally"),
                                       new string[] { "vkbasalt_global" },
                                       vkbasalt_global_button, vkbasalt_global_button);
        search_controller.add_setting ("other_box", "vkBasalt", _ ("Hotkey"),
                                       _ ("vkBasalt toggle shortcut"),
                                       new string[] { "vkbasalt_hotkey" },
                                       hotkey_recorder, hotkey_recorder);
        search_controller.add_setting ("other_box", _ ("ReShade Shaders"), _ ("Select ReShade folder"),
                                       _ ("Apply an existing ReShade folder by its path"),
                                       new string[] { "reshade_path" },
                                       reshade_button, reshade_button);
    }

    public void set_reshade_button_text (string text) {
        var current_child = reshade_button.get_child ();
        if (current_child is Label) {
            ((Label) current_child).set_text (text);
        } else {
            var label = new Label (text);
            label.set_ellipsize (Pango.EllipsizeMode.END);
            label.set_max_width_chars (20);
            label.set_hexpand (true);
            label.set_halign (Align.CENTER);
            reshade_button.set_child (label);
        }

        if (text == _("Select ReShade folder")) {
            reshade_button.set_tooltip_text (_("Choose an existing ReShade folder. Only its path is used; files stay where they are."));
        } else {
            reshade_button.set_tooltip_text (_("Selected ReShade folder: %s").printf (text));
        }
        reshade_clear_button.set_visible (text != _("Select ReShade folder"));
    }

    public string get_reshade_button_text () {
        var child = reshade_button.get_child ();
        if (child is Label) {
            return ((Label) child).get_text ();
        }
        return "";
    }

    Box create_reshade_header () {
        var header = new Box (Orientation.VERTICAL, 4);

        var separator = new Separator (Orientation.HORIZONTAL);
        separator.set_margin_start (FLOW_BOX_MARGIN);
        separator.set_margin_end (FLOW_BOX_MARGIN);
        separator.set_margin_top (FLOW_BOX_MARGIN);
        header.append (separator);

        var title = new Label (_("ReShade Shaders"));
        title.add_css_class ("title-4");
        title.set_halign (Align.START);
        title.set_margin_top (8);
        title.set_margin_start (FLOW_BOX_MARGIN);
        title.set_margin_end (FLOW_BOX_MARGIN);
        header.append (title);

        return header;
    }

    void hide_reshade_section () {
        if (reshade_header_box != null) {
            this.remove (reshade_header_box);
            reshade_header_box = null;
        }

        clear_reshade_content ();
        reshade_switches.clear ();
        reshade_labels.clear ();
        reshade_rows.clear ();
    }

    public void update_reshade_section () {
        hide_reshade_section ();

        if (get_reshade_button_text () != _("Select ReShade folder")) {
            reshade_header_box = create_reshade_header ();
            this.insert_child_after (reshade_header_box, main_flow_box);
            populate_reshade_flow_box ();
        }

        if (search_enabled) {
            register_search_items ();
        }
    }

    void on_reshade_button_clicked () {
        var folder_chooser = new Gtk.FileDialog ();
        folder_chooser.title = _("Select Reshade folder");

        Gtk.Window? parent_window = this.get_root () as Gtk.Window;

        folder_chooser.select_folder.begin (parent_window, null, (obj, res) => {
            try {
                File? folder = folder_chooser.select_folder.end (res);
                if (folder != null) {
                    string folder_path = folder.get_path ();
                    ShaderSources.clear_enabled ();
                    active_shader_sources.clear ();
                    install_shader_folder (folder_path);
                }
            } catch (Error e) {
                if (e.matches (Gtk.DialogError.quark (), Gtk.DialogError.DISMISSED)
                    || e.matches (Gtk.DialogError.quark (), Gtk.DialogError.CANCELLED)) {
                    return;
                }
                print (_("Error selecting folder: %s\n"), e.message);
            }
        });
    }

    void apply_enabled_sources (bool just_downloaded = false, bool show_notice = true) {
        try {
            active_shader_sources = ShaderSources.rebuild_combined ();
        } catch (Error e) {
            show_info_dialog (_("Failed to apply shader sources"), e.message);
            return;
        }
        if (active_shader_sources.size == 0) {
            on_reshade_clear_button_clicked ();
            return;
        }
        install_shader_folder (ShaderSources.combined_root (), just_downloaded, show_notice);
    }

    void install_shader_folder (string folder_path, bool just_downloaded = false, bool show_notice = true) {
        var folder = File.new_for_path (folder_path);
        bool combined = active_shader_sources.size > 0
            && ShaderSources.normalize_path (folder_path) == ShaderSources.normalize_path (ShaderSources.combined_root ());
        if (!combined) active_shader_sources.clear ();
                    var previous_states = new Gee.HashMap<string, bool> ();
                    foreach (var switch_widget in reshade_switches) {
                        string shader_name = switch_widget.get_name ().replace ("reshade_", "");
                        previous_states[shader_name] = switch_widget.get_active ();
                    }

                    string button_text = folder_path;
                    if (combined) {
                        button_text = active_shader_sources.size == 1
                            ? shader_source_name (active_shader_sources[0])
                            : _("Shader sources: %d").printf (active_shader_sources.size);
                    }
                    set_reshade_button_text (button_text);
                    reshade_folders_path = "%s/".printf (folder_path);
                    reshade_texture_path = "%s/textures".printf (folder_path);
                    reshade_include_path = "%s/shaders".printf (folder_path);

                    reshade_shaders.clear ();
                    File shaders_folder = folder.get_child ("shaders");

                    if (shaders_folder.query_exists ()) {
                        try {
                            FileEnumerator enumerator = shaders_folder.enumerate_children (
                                "standard::name,standard::type",
                                FileQueryInfoFlags.NONE
                            );

                            FileInfo file_info;

                            while ((file_info = enumerator.next_file ()) != null) {
                                string filename = file_info.get_name ();

                                if (filename.has_suffix (".fx")) {
                                    string name_without_extension = filename.substring (0, filename.length - 3);
                                    reshade_shaders.add (name_without_extension);
                                }
                            }

                        } catch (Error e) {
                            print (_("Error reading shaders folder: %s\n"), e.message);
                        }
                    }

                    update_reshade_section ();

                    is_loading = true;
                    vk_loader.apply_reshade_states (this, previous_states);
                    is_loading = false;

                    saver.save_states (this);

                    if (show_notice) {
                        if (just_downloaded) {
                            show_info_dialog (_("Shader pack downloaded and applied"),
                                _("Shader effects: %d\nDownloaded files stay in MangoJuice until you delete this source.").printf (reshade_shaders.size));
                        } else {
                            show_info_dialog (_("ReShade folder applied"),
                                _("Shader effects: %d\nOnly the selected folder path is used; files stay where they are.").printf (reshade_shaders.size));
                        }
                    }
    }

#if HAVE_SOUP
    bool shader_download_active = false;

    bool is_shader_path_active (string path) {
        string current = ShaderSources.normalize_path (reshade_folders_path);
        string candidate = ShaderSources.normalize_path (path);
        return current != "" && current == candidate;
    }

    void style_source_button (Gtk.Button button, string tooltip) {
        button.add_css_class ("flat");
        button.tooltip_text = tooltip;
        button.halign = Align.CENTER;
        button.valign = Align.CENTER;
        button.set_size_request (34, 34);
        button.update_property (Gtk.AccessibleProperty.LABEL, tooltip, -1);
    }

    Gtk.Button create_source_download_button (Adw.Dialog dialog, string url, string tooltip) {
        var button = new Gtk.Button.from_icon_name ("folder-download-symbolic");
        style_source_button (button, tooltip);
        button.clicked.connect (() => {
            dialog.close ();
            download_shaders.begin (url);
        });
        return button;
    }

    Gtk.Switch create_source_enabled_switch (ShaderSource source) {
        var toggle = new Gtk.Switch ();
        toggle.active = source.enabled;
        toggle.valign = Align.CENTER;
        string label = _("Include shaders from this source");
        toggle.tooltip_text = label;
        toggle.update_property (Gtk.AccessibleProperty.LABEL, label, -1);
        toggle.state_set.connect ((state) => {
            try {
                ShaderSources.set_enabled (source.path, state);
            } catch (Error e) {
                show_info_dialog (_("Failed to update shader source"), e.message);
                return true;
            }
            apply_enabled_sources (false, false);
            return false;
        });
        return toggle;
    }

    Gtk.Button create_source_delete_button (string path, ShaderDialogRefresh? refresh) {
        var button = new Gtk.Button.from_icon_name ("user-trash-symbolic");
        style_source_button (button, _("Delete downloaded shaders"));
        button.clicked.connect (() => {
            if (delete_shader_source (path) && refresh != null) {
                refresh ();
            }
        });
        return button;
    }

    bool delete_shader_source (string path) {
        bool was_active = is_shader_path_active (path);
        bool was_enabled = ShaderSources.is_enabled (path);
        try {
            ShaderExtractor.remove_directory (path);
        } catch (Error e) {
            show_info_dialog (_("Failed to delete shaders"), e.message);
            return false;
        }
        if (was_enabled) {
            apply_enabled_sources (false, false);
        } else if (was_active) {
            on_reshade_clear_button_clicked ();
        }
        return true;
    }

    Adw.ActionRow create_source_row (string title, string subtitle) {
        var row = new Adw.ActionRow ();
        row.title = title;
        row.subtitle = subtitle;
        row.title_lines = 1;
        row.activatable = false;
        row.selectable = false;
        row.title_selectable = false;
        row.subtitle_selectable = false;
        return row;
    }

    void add_installed_source_actions (Adw.ActionRow row, ShaderSource source, Adw.Dialog dialog, ShaderDialogRefresh? refresh) {
        row.add_suffix (create_source_enabled_switch (source));
        row.add_suffix (create_source_delete_button (source.path, refresh));
    }

    Adw.ActionRow create_recommended_source_row (ShaderSource? source, Adw.Dialog dialog, ShaderDialogRefresh? refresh) {
        if (source == null) {
            var row = create_source_row ("MangoJuice ReShade v1", _("Ready to download — no URL required"));
            row.add_suffix (create_source_download_button (dialog, ShaderSources.RECOMMENDED_URL, _("Download")));
            return row;
        }
        var row = create_source_row ("MangoJuice ReShade v1", _("Toggle the switch to include this source"));
        add_installed_source_actions (row, source, dialog, refresh);
        return row;
    }

    Adw.ActionRow create_saved_source_row (ShaderSource source, Adw.Dialog dialog, ShaderDialogRefresh? refresh) {
        var row = create_source_row (
            ShaderSources.source_name (source.url),
            "%s\n%s".printf (_("Toggle the switch to include this source"), source.url)
        );
        row.subtitle_lines = 2;
        add_installed_source_actions (row, source, dialog, refresh);
        return row;
    }

    void show_shader_download () {
        if (shader_download_active) return;
        var dialog = new Adw.Dialog ();
        dialog.title = _("Download Reshade shaders");
        dialog.content_width = 480;
        dialog.content_height = 520;

        var toolbar = new Adw.ToolbarView ();

        var header = new Adw.HeaderBar ();
        header.show_start_title_buttons = false;
        header.show_end_title_buttons = true;
        header.show_back_button = false;

        var header_title = new Gtk.Label (_("Download Reshade shaders"));
        header_title.add_css_class ("title-4");
        header_title.xalign = 0.5f;
        header_title.halign = Gtk.Align.CENTER;
        header_title.ellipsize = Pango.EllipsizeMode.END;
        header.set_title_widget (header_title);
        toolbar.add_top_bar (header);

        var scrolled = new Gtk.ScrolledWindow ();
        scrolled.hscrollbar_policy = Gtk.PolicyType.NEVER;
        scrolled.vexpand = true;

        var clamp = new Adw.Clamp ();
        clamp.maximum_size = 480;
        clamp.tightening_threshold = 480;
        // Keep 13px side margins for rows on both desktop and narrow/mobile widths.
        clamp.margin_start = 13;
        clamp.margin_end = 13;
        clamp.margin_top = 18;
        clamp.margin_bottom = 18;

        var content = new Gtk.Box (Orientation.VERTICAL, 18);
        content.hexpand = true;
        clamp.set_child (content);
        scrolled.set_child (clamp);
        toolbar.set_content (scrolled);

        var description = new Gtk.Label (_("Download packs or add your own URL. Enable any number of sources with switches; they are applied together until you delete them."));
        description.wrap = true;
        description.xalign = 0;
        description.add_css_class ("dim-label");
        content.append (description);

        var recommended = new Adw.PreferencesGroup ();
        recommended.title = _("Recommended by MangoJuice");
        content.append (recommended);

        var custom = new Adw.PreferencesGroup ();
        custom.title = _("Custom archive");
        custom.description = _("Paste a direct link to a ZIP or tar.gz archive. Added links stay in the saved list below.");
        var entry = new Adw.EntryRow ();
        entry.title = _("Archive URL");
        entry.enable_emoji_completion = false;
        custom.add (entry);
        content.append (custom);

        var saved_group = new Adw.PreferencesGroup ();
        saved_group.title = _("Added custom sources");
        saved_group.description = _("Third-party sources stay here until you delete their downloaded shaders.");
        content.append (saved_group);

        Adw.ActionRow? recommended_row = null;
        var saved_rows = new ArrayList<Gtk.Widget> ();
        ShaderDialogRefresh? refresh_sources = null;
        refresh_sources = () => {
            if (recommended_row != null) recommended.remove (recommended_row);
            foreach (var row in saved_rows) {
                saved_group.remove (row);
            }
            saved_rows.clear ();

            var sources = ShaderSources.list_installed (reshade_folders_path);
            ShaderSource? recommended_source = null;
            foreach (var source in sources) {
                if (source.recommended) {
                    if (recommended_source == null) recommended_source = source;
                    continue;
                }
                var row = create_saved_source_row (source, dialog, refresh_sources);
                saved_group.add (row);
                saved_rows.add (row);
            }
            recommended_row = create_recommended_source_row (recommended_source, dialog, refresh_sources);
            recommended.add (recommended_row);
            saved_group.visible = saved_rows.size > 0;
        };

        var custom_button = new Gtk.Button.from_icon_name ("folder-download-symbolic");
        style_source_button (custom_button, _("Download from URL"));
        entry.changed.connect (() => {
            string url = entry.text.strip ();
            bool show_download = url.has_prefix ("http://") || url.has_prefix ("https://");
            bool suffix_added = custom_button.get_parent () != null;
            if (show_download && !suffix_added) {
                entry.add_suffix (custom_button);
            } else if (!show_download && suffix_added) {
                entry.remove (custom_button);
            }
        });
        custom_button.clicked.connect (() => {
            string url = entry.text.strip ();
            dialog.close ();
            download_shaders.begin (url);
        });

        refresh_sources ();

        dialog.set_child (toolbar);
        dialog.present (this.get_root () as Gtk.Window);
    }

    async void download_shaders (string url) {
        string? temporary = null;
        shader_download_active = true;
        var progress = new Adw.AlertDialog (_("Installing ReShade shaders"), _("Downloading archive…"));
        var spinner = new Gtk.Spinner ();
        spinner.start ();
        progress.set_extra_child (spinner);
        progress.can_close = false;
        progress.present (this.get_root () as Gtk.Window);
        var session = new Soup.Session ();
        session.timeout = 120;
        try {
            if (!url.has_prefix ("https://") && !url.has_prefix ("http://"))
                throw new IOError.INVALID_ARGUMENT (_("Enter an HTTP or HTTPS URL."));
            temporary = DirUtils.make_tmp ("mangojuice-shaders-XXXXXX");
            var message = new Soup.Message ("GET", url);
            if (message == null) throw new IOError.INVALID_ARGUMENT (_("Invalid URL"));
            var stream = yield session.send_async (message, Priority.DEFAULT, null);
            if (message.status_code != 200)
                throw new IOError.FAILED ("HTTP %u".printf (message.status_code));
            var archive = File.new_for_path (Path.build_filename (temporary, "archive"));
            var output = yield archive.create_async (FileCreateFlags.NONE, Priority.DEFAULT, null);
            yield output.splice_async (stream, OutputStreamSpliceFlags.CLOSE_SOURCE | OutputStreamSpliceFlags.CLOSE_TARGET, Priority.DEFAULT, null);
            progress.body = _("Extracting and installing shaders…");
            string installed_path = ShaderExtractor.extract (
                archive.get_path (),
                ShaderSources.download_root ()
            );
            ShaderSources.remove_duplicate_sources (url, installed_path);
            ShaderSources.mark_source (installed_path, url);
            ShaderSources.set_enabled (installed_path, true);
            progress.can_close = true;
            progress.close ();
            apply_enabled_sources (true, true);
        } catch (Error e) {
            progress.can_close = true;
            progress.close ();
            show_info_dialog (_("Shader download failed"), e.message);
        } finally {
            shader_download_active = false;
            session.abort ();
            if (temporary != null) {
                try { ShaderExtractor.remove_directory (temporary); }
                catch (Error e) { warning ("%s", e.message); }
            }
        }
    }
#endif

    void show_info_dialog (string title, string message) {
        var dialog = new Adw.AlertDialog (title, message);
        dialog.add_response ("ok", "OK");
        dialog.set_default_response ("ok");
        dialog.present (this.get_root () as Gtk.Window);
    }

    public bool is_switch_active (string switch_name) {
        foreach (var switch_widget in switches) {
            if (switch_widget.get_name () == switch_name) {
                return switch_widget.get_active ();
            }
        }
        return false;
    }

    void restart_vkcube () {
        test_runner.run_test_with_vkbasalt ();
    }

    public bool is_reshade_switch_active (string shader_name) {
        foreach (var switch_widget in reshade_switches) {
            if (switch_widget.get_name () == "reshade_" + shader_name) {
                return switch_widget.get_active ();
            }
        }
        return false;
    }

    public bool is_scale_active (Scale scale, string switch_name) {
        return is_switch_active (switch_name);
    }

    void create_scale_with_entry (
        FlowBox flow_box, string label_text,
        double min, double max, double step,
        double initial_value, string format, string switch_name
    ) {
        var main_box = new Box (Orientation.VERTICAL, 6);

        var label = new Label (label_text);
        label.set_halign (Align.START);
        label.set_hexpand (true);
        label.set_markup ("<b>%s</b>".printf (label_text));
        label.set_margin_start (12);

        var scale_entry_button_box = new Box (Orientation.HORIZONTAL, 0);
        scale_entry_button_box.set_hexpand (true);

        var adjustment = new Adjustment (initial_value, min, max, step, step, 0.0);
        var scale = new Scale (Orientation.HORIZONTAL, adjustment);
        scale.set_hexpand (true);
        scale.set_margin_start (6);
        scale.set_margin_end (6);
        scale.set_size_request (200, -1);

        var entry = new Entry ();
        entry.set_max_width_chars (MAX_WIDTH_CHARS);
        entry.set_width_chars (WIDTH_CHARS);
        entry.set_hexpand (false);
        entry.set_valign (Align.CENTER);
        entry.set_input_purpose (InputPurpose.NUMBER);
        entry.add_css_class ("linked");

        var reset_button = new Button.from_icon_name ("view-refresh-symbolic");
        reset_button.set_focusable (false);
        reset_button.set_valign (Align.CENTER);
        reset_button.add_css_class ("linked");
        reset_button.set_visible (false);
        reset_button.set_tooltip_text (_ ("Reset to the default value"));

        var entry_container = new Box (Orientation.HORIZONTAL, 0);
        entry_container.append (entry);
        entry_container.append (reset_button);
        entry_container.add_css_class ("linked");

        bool is_updating = false;

        scale.value_changed.connect (() => {
            if (!is_updating) {
                is_updating = true;
                GLib.Idle.add (() => {
                    update_entry_from_scale (scale, entry, format);
                    if (!is_loading) {
                        saver.save_states (this);
                    }
                    is_updating = false;
                    return false;
                });
            }
        });

        entry.activate.connect (() => {
            if (!is_updating) {
                update_scale_from_entry (scale, entry, min, max, format);
            }
        });

        reset_button.clicked.connect (() => {
            if (!is_updating) {
                is_updating = true;
                scale.set_value (initial_value);
                update_entry_from_scale (scale, entry, format);
                if (!is_loading) {
                    saver.save_states (this);
                }
                is_updating = false;
            }
        });

        var focus_controller = new EventControllerFocus ();
        focus_controller.enter.connect (() => {
            reset_button.set_visible (true);
        });
        focus_controller.leave.connect (() => {
            Timeout.add (300, () => {
                if (!reset_button.has_focus) {
                    reset_button.set_visible (false);
                }
                return false;
            });
        });
        entry.add_controller (focus_controller);

        scale_entry_button_box.append (scale);
        scale_entry_button_box.append (entry_container);

        main_box.append (label);
        main_box.append (scale_entry_button_box);

        scales.add (scale);
        entries.add (entry);
        scale_labels.add (label);

        if (!switch_scale_map.has_key (switch_name)) {
            switch_scale_map[switch_name] = new ArrayList<Scale> ();
            switch_entry_map[switch_name] = new ArrayList<Entry> ();
            switch_reset_map[switch_name] = new ArrayList<Button> ();
        }
        switch_scale_map[switch_name].add (scale);
        switch_entry_map[switch_name].add (entry);
        switch_reset_map[switch_name].add (reset_button);

        flow_box.insert (main_box, -1);
    }

    void update_scale_entry_reset_state (Switch switch_widget) {
        string switch_name = switch_widget.get_name ();
        if (switch_scale_map.has_key (switch_name)) {
            var scales = switch_scale_map[switch_name];
            var entries = switch_entry_map[switch_name];
            var reset_buttons = switch_reset_map[switch_name];

            bool is_active = switch_widget.get_active ();
            foreach (var scale in scales) {
                scale.set_sensitive (is_active);
            }
            foreach (var entry in entries) {
                entry.set_sensitive (is_active);
            }
            foreach (var reset_button in reset_buttons) {
                reset_button.set_sensitive (is_active);
                if (!is_active) {
                    reset_button.set_visible (false);
                }
            }
        }
    }

    void update_entry_from_scale (Scale scale, Entry entry, string format) {
        double value = scale.get_value ();
        if (format == "%d") {
            entry.set_text ("%d".printf ((int) value));
        } else {
            entry.set_text (format.printf (value).replace (",", "."));
        }
    }

    void update_scale_from_entry (Scale scale, Entry entry, double min, double max, string format) {
        string text = entry.get_text ();
        double value = 0;

        if (double.try_parse (text, out value)) {
            if (value >= min && value <= max) {
                scale.set_value (value);
            } else {
                entry.set_text (
                    format == "%d"
                    ? "%d".printf ((int) scale.get_value ())
                    : format.printf (scale.get_value ()).replace (",", ".")
                );
            }
        } else {
            entry.set_text (
                format == "%d"
                ? "%d".printf ((int) scale.get_value ())
                : format.printf (scale.get_value ()).replace (",", ".")
            );
        }
    }

    void create_switches_and_labels (
        Box parent_box, string title,
        ArrayList<Switch> switches, ArrayList<Label> labels,
        string[] config_vars, string[] label_texts, string[] label_texts_2
    ) {
        var label = new Label (title);
        label.add_css_class ("title-4");
        label.set_margin_top (FLOW_BOX_MARGIN);
        label.set_margin_start (FLOW_BOX_MARGIN);
        label.set_margin_end (FLOW_BOX_MARGIN);
        label.set_halign (Align.START);
        label.set_markup ("%s".printf (title));
        parent_box.append (label);

        var flow_box = new FlowBox ();
        flow_box.set_homogeneous (true);
        flow_box.set_row_spacing (FLOW_BOX_ROW_SPACING);
        flow_box.set_column_spacing (FLOW_BOX_COLUMN_SPACING);
        flow_box.set_margin_top (FLOW_BOX_MARGIN);
        flow_box.set_margin_bottom (FLOW_BOX_MARGIN);
        flow_box.set_margin_start (FLOW_BOX_MARGIN);
        flow_box.set_margin_end (FLOW_BOX_MARGIN);
        flow_box.set_selection_mode (SelectionMode.NONE);

        for (int i = 0; i < config_vars.length; i++) {
            var row_box = new Box (Orientation.HORIZONTAL, MAIN_BOX_SPACING);
            row_box.set_hexpand (true);
            row_box.set_valign (Align.CENTER);

            var switch_widget = new Switch ();
            switch_widget.set_valign (Align.CENTER);
            switch_widget.set_name (config_vars[i]);
            switches.add (switch_widget);

            var text_box = new Box (Orientation.VERTICAL, 0);
            text_box.set_valign (Align.CENTER);
            text_box.set_halign (Align.START);
            text_box.set_size_request (160, -1);

            var label1 = new Label (null);
            string label1_text = label_texts[i] ?? "";
            label1.set_markup ("<b>%s</b>".printf (label1_text));
            label1.set_halign (Align.START);
            label1.set_hexpand (false);
            label1.set_ellipsize (Pango.EllipsizeMode.END);
            label1.set_max_width_chars (20);

            string label2_text = label_texts_2[i] ?? "";
            var label2 = new Label (label2_text);
            label2.set_halign (Align.START);
            label2.set_hexpand (false);
            label2.add_css_class ("dim-label");
            label2.set_ellipsize (Pango.EllipsizeMode.END);
            label2.set_max_width_chars (25);

            label1.set_markup ("<b>%s</b>".printf (label1_text));
            label2.set_markup ("<span size='9000'>%s</span>".printf (label2_text));

            text_box.append (label1);
            text_box.append (label2);

            row_box.append (switch_widget);
            row_box.append (text_box);
            flow_box.insert (row_box, -1);

            labels.add (label1);
            switch_descriptions.add (label2);
            switch_rows.add (row_box);
        }

        parent_box.append (flow_box);
    }

    bool is_flatpak_runtime () {
        string? flatpak_id = Environment.get_variable ("FLATPAK_ID");
        return flatpak_id != null && flatpak_id != "";
    }

    bool read_host_file (string path, out string contents) {
        contents = "";
        if (is_flatpak_runtime ()) {
            try {
                string standard_output;
                string standard_error;
                int exit_status;
                Process.spawn_command_line_sync (
                    "flatpak-spawn --host cat " + path,
                    out standard_output, out standard_error, out exit_status
                );
                if (exit_status != 0) return false;
                contents = standard_output;
                return true;
            } catch (Error e) {
                stderr.printf ("Error reading host file %s: %s\n", path, e.message);
                return false;
            }
        }
        try {
            FileUtils.get_contents (path, out contents);
            return true;
        } catch (Error e) {
            stderr.printf ("Error reading file %s: %s\n", path, e.message);
            return false;
        }
    }

    bool host_environment_has_vkbasalt () {
        string file_contents;
        if (!read_host_file ("/etc/environment", out file_contents)) {
            return false;
        }
        foreach (string line in file_contents.split ("\n")) {
            if (line.strip () == "ENABLE_VKBASALT=1") {
                return true;
            }
        }
        return false;
    }

    void set_flatpak_steam_global_vkbasalt (bool enabled) {
        if (!is_flatpak_runtime ()) return;
        try {
            int info_status;
            Process.spawn_command_line_sync (
                "flatpak-spawn --host flatpak info com.valvesoftware.Steam",
                null, null, out info_status
            );
            if (info_status != 0) return;
            string override_arg = enabled
                ? "--env=ENABLE_VKBASALT=1"
                : "--unset-env=ENABLE_VKBASALT";
            Process.spawn_command_line_sync (
                "flatpak-spawn --host flatpak override --user " + override_arg + " com.valvesoftware.Steam"
            );
        } catch (Error e) {
            stderr.printf ("Error updating Flatpak Steam override: %s\n", e.message);
        }
    }

    void on_vkbasalt_global_button_clicked () {
        bool success = false;
        string prefix = is_flatpak_runtime () ? "flatpak-spawn --host " : "";

        if (vkbasalt_global_enabled) {
            try {
                Process.spawn_command_line_sync (
                    prefix + "pkexec sed -i '/ENABLE_VKBASALT=1/d' /etc/environment"
                );
                if (!host_environment_has_vkbasalt ()) {
                    success = true;
                    vkbasalt_global_enabled = false;
                    vkbasalt_global_button.remove_css_class ("suggested-action");
                    set_flatpak_steam_global_vkbasalt (false);
                }
            } catch (Error e) {
                stderr.printf ("Error deleting ENABLE_VKBASALT from /etc/environment: %s\n", e.message);
            }
        } else {
            try {
                Process.spawn_command_line_sync (
                    prefix + "pkexec sh -c 'echo \"ENABLE_VKBASALT=1\" >> /etc/environment'"
                );
                if (host_environment_has_vkbasalt ()) {
                    success = true;
                    vkbasalt_global_enabled = true;
                    vkbasalt_global_button.add_css_class ("suggested-action");
                    set_flatpak_steam_global_vkbasalt (true);
                }
            } catch (Error e) {
                stderr.printf ("Error adding ENABLE_VKBASALT to /etc/environment: %s\n", e.message);
            }
        }

        if (success) {
            check_vkbasalt_global_status ();
            show_restart_warning ();
        } else {
            stderr.printf ("Failed to modify /etc/environment.\n");
        }
    }

    void check_vkbasalt_global_status () {
        if (host_environment_has_vkbasalt ()) {
            vkbasalt_global_enabled = true;
            vkbasalt_global_button.add_css_class ("suggested-action");
        } else {
            vkbasalt_global_enabled = false;
            vkbasalt_global_button.remove_css_class ("suggested-action");
        }
    }

    void show_restart_warning () {
        var dialog = new Adw.AlertDialog (
            "Warning",
            "The changes will take effect only after the system is restarted."
        );
        dialog.add_response ("ok", "OK");
        dialog.add_response ("restart", "Restart");
        dialog.set_default_response ("ok");
        dialog.set_response_appearance ("restart", Adw.ResponseAppearance.SUGGESTED);

        dialog.present (this.get_root () as Gtk.Window);

        dialog.response.connect ((response) => {
            if (response == "restart") {
                try {
                    string reboot_command = is_flatpak_runtime ()
                        ? "flatpak-spawn --host reboot"
                        : "reboot";
                    Process.spawn_command_line_sync (reboot_command);
                } catch (Error e) {
                    stderr.printf ("Error when restarting the system: %s\n", e.message);
                }
            }
            dialog.destroy ();
        });
    }

}
}
