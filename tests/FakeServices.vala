/* Stand-ins for oculus-modelsd (on the bus and on its socket) and the desktop portal */

public class Calls {
    private static Mutex mutex;
    private static string[] made = {};
    // The next call with this name is refused
    public static string refuse = "";

    public static void add (string call) {
        mutex.lock ();
        made += call;
        mutex.unlock ();
    }

    public static bool has (string call) {
        mutex.lock ();
        var found = false;
        foreach (unowned string c in made) {
            found = found || c == call;
        }

        mutex.unlock ();
        return found;
    }

    public static void clear () {
        mutex.lock ();
        made = {};
        mutex.unlock ();
    }

    public static void record (string call) throws DBusError {
        add (call);
        if (refuse == call.split (" ")[0]) {
            refuse = "";
            throw new DBusError.FAILED ("the service said no");
        }
    }
}

[DBus (name = "com.oculusdesktop.Models1")]
public class FakeModels : Object {
    public static string hardware = "{\"gpus\":[],\"ram_bytes\":0,\"npu\":false,\"power\":\"ac\"}";
    public static string catalog = "{\"models\":[]}";
    public static string[] installed = {};
    public static string installs = "{\"installs\":[]}";
    public static string updates = "[]";
    public static string providers = "{}";
    public static string test_result = "{\"ok\":true,\"models\":3}";

    public string get_hardware () throws DBusError, IOError { return hardware; }
    public string get_catalog () throws DBusError, IOError { return catalog; }
    public string[] list_installed () throws DBusError, IOError { return installed; }
    public void install (string id) throws DBusError, IOError {}
    public void start_install (string id) throws DBusError, IOError { Calls.record ("StartInstall " + id); }
    public void start_update (string id) throws DBusError, IOError { Calls.record ("StartUpdate " + id); }
    public void cancel_install (string id) throws DBusError, IOError { Calls.record ("CancelInstall " + id); }
    public string get_installs () throws DBusError, IOError { return installs; }
    public string check_updates () throws DBusError, IOError { return updates; }
    public void update (string id) throws DBusError, IOError {}
    public void remove (string id) throws DBusError, IOError {
        Calls.record ("Remove " + id);
        string[] left = {};
        foreach (unowned string model in installed) {
            if (model != id) {
                left += model;
            }
        }

        installed = left;
    }
    public string get_providers () throws DBusError, IOError { return providers; }
    public void set_provider_key (string provider, string key) throws DBusError, IOError {
        Calls.record ("SetProviderKey %s %s".printf (provider, key));
    }
    public void clear_provider_key (string provider) throws DBusError, IOError {
        Calls.record ("ClearProviderKey " + provider);
    }
    public void set_provider_enabled (string provider, bool on) throws DBusError, IOError {
        Calls.record ("SetProviderEnabled %s %s".printf (provider, on.to_string ()));
    }
    public void set_cloud_enabled (bool on) throws DBusError, IOError {
        Calls.record ("SetCloudEnabled " + on.to_string ());
    }
    public string test_provider (string provider) throws DBusError, IOError {
        Calls.record ("TestProvider " + provider);
        return test_result;
    }
    public void install_claude () throws DBusError, IOError { Calls.record ("InstallClaude"); }
    public void start_claude_login () throws DBusError, IOError { Calls.record ("StartClaudeLogin"); }
    public void claude_login_code (string code) throws DBusError, IOError { Calls.record ("ClaudeLoginCode " + code); }
    public void cancel_claude_login () throws DBusError, IOError { Calls.record ("CancelClaudeLogin"); }
    public void sign_out_claude () throws DBusError, IOError { Calls.record ("SignOutClaude"); }
}

[DBus (name = "org.freedesktop.portal.Settings")]
public class FakePortal : Object {
    public Variant read_one (string space, string key) throws DBusError, IOError {
        switch (key) {
            case "color-scheme":
                return new Variant.uint32 (0);
            default:
                throw new IOError.NOT_FOUND ("no such setting");
        }
    }

    public Variant read (string space, string key) throws DBusError, IOError {
        return new Variant.variant (read_one (space, key));
    }
}

private DBusConnection service_bus;

/* A signal from the model service */
void announce (string signal_name, Variant parameters) {
    try {
        service_bus.emit_signal (null, "/com/oculusdesktop/Models1", "com.oculusdesktop.Models1", signal_name,
                                 parameters);
    } catch (Error e) {
        error (e.message);
    }
}

void start_fake_services () {
    var ready = new AsyncQueue<string> ();
    new Thread<void> ("services", () => {
        var context = new MainContext ();
        context.push_thread_default ();
        try {
            service_bus = new DBusConnection.for_address_sync (
                Environment.get_variable ("DBUS_SESSION_BUS_ADDRESS"),
                DBusConnectionFlags.AUTHENTICATION_CLIENT | DBusConnectionFlags.MESSAGE_BUS_CONNECTION);
            service_bus.register_object ("/com/oculusdesktop/Models1", new FakeModels ());
            service_bus.register_object ("/org/freedesktop/portal/desktop", new FakePortal ());
            foreach (unowned string name in new string[] { "com.oculusdesktop.Models1", "org.freedesktop.portal.Desktop" }) {
                service_bus.call_sync ("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
                                       "RequestName", new Variant ("(su)", name, 0), null, DBusCallFlags.NONE, -1);
            }

            ready.push ("ready");
            new MainLoop (context).run ();
        } catch (Error e) {
            error (e.message);
        }
    });
    ready.pop ();
}

/* The service's Unix socket, which holds what each app may do with models elsewhere */
public class FakeSocket {
    public static string apps = "{}";

    public static void start (string path) {
        var listener = new SocketListener ();
        try {
            listener.add_address (new UnixSocketAddress (path), SocketType.STREAM, SocketProtocol.DEFAULT, null, null);
        } catch (Error e) {
            error (e.message);
        }

        new Thread<void> ("socket", () => {
            while (true) {
                try {
                    var connection = listener.accept ();
                    var input = new DataInputStream (connection.input_stream);
                    input.newline_type = DataStreamNewlineType.CR_LF;
                    var request = input.read_line ().split (" ");
                    var length = 0;
                    string line;
                    while ((line = input.read_line ()) != null && line != "") {
                        if (line.has_prefix ("Content-Length: ")) {
                            length = int.parse (line.substring (16));
                        }
                    }

                    var body = new uint8[length + 1];
                    size_t read = 0;
                    if (length > 0) {
                        input.read_all (body[0:length], out read);
                    }

                    body[length] = 0;
                    Calls.add ("%s %s %s".printf (request[0], request[1], (string) body));
                    connection.output_stream.write_all (
                        "HTTP/1.0 200 OK\r\nContent-Type: application/json\r\n\r\n{\"apps\":%s}".printf (apps).data,
                        null);
                    connection.close ();
                } catch (Error e) {
                    error (e.message);
                }
            }
        });
    }
}
