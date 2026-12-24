/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

[DBus (name = "com.oculusdesktop.Models1")]
public interface AI.ModelsService : Object {
    public abstract async string get_hardware () throws DBusError, IOError;
    public abstract async string get_catalog () throws DBusError, IOError;
    public abstract async string[] list_installed () throws DBusError, IOError;
    public abstract async void install (string id) throws DBusError, IOError;
    // These return at once: the download goes on in the service, which reports it in GetInstalls and InstallProgress
    public abstract async void start_install (string id) throws DBusError, IOError;
    public abstract async void start_update (string id) throws DBusError, IOError;
    public abstract async void cancel_install (string id) throws DBusError, IOError;
    public abstract async string get_installs () throws DBusError, IOError;
    public abstract async string check_updates () throws DBusError, IOError;
    public abstract async void update (string id) throws DBusError, IOError;
    public abstract async void remove (string id) throws DBusError, IOError;
    // Cloud providers. Keys go in here and never come back out: the service keeps them in the keyring.
    public abstract async string get_providers () throws DBusError, IOError;
    public abstract async void set_provider_key (string provider, string key) throws DBusError, IOError;
    public abstract async void clear_provider_key (string provider) throws DBusError, IOError;
    public abstract async void set_provider_enabled (string provider, bool on) throws DBusError, IOError;
    public abstract async void set_cloud_enabled (bool on) throws DBusError, IOError;
    public abstract async string test_provider (string provider) throws DBusError, IOError;
    // Claude through the person's own plan (the vendor's program, signed in by the person)
    public abstract async void install_claude () throws DBusError, IOError;
    public abstract async void start_claude_login () throws DBusError, IOError;
    public abstract async void claude_login_code (string code) throws DBusError, IOError;
    public abstract async void cancel_claude_login () throws DBusError, IOError;
    public abstract async void sign_out_claude () throws DBusError, IOError;
    public signal void claude_login (string state, string url);
    public signal void install_state (string id, string state, string message);
    public signal void install_progress (string id, string json);
}

// What the page needs from the model service (oculus-modelsd, started on the first call).
public class AI.ModelsClient : Object {
    public ModelsService service { get; private set; }

    public async bool connect_to_service () {
        try {
            service = yield Bus.get_proxy<ModelsService> (BusType.SESSION, "com.oculusdesktop.Models1", "/com/oculusdesktop/Models1");
            yield service.get_hardware ();
            return true;
        } catch (Error e) {
            warning ("The model service is not available: %s", e.message);
            return false;
        }
    }

    public static Json.Array parse_array (string text) throws Error {
        var parser = new Json.Parser ();
        parser.load_from_data (text);
        return parser.get_root ().get_array ();
    }

    public static Json.Object parse (string text) throws Error {
        var parser = new Json.Parser ();
        parser.load_from_data (text);
        return parser.get_root ().get_object ();
    }
}
