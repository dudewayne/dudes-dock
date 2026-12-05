//
//  Copyright (C) 2026 Dudemeister
//
//  This file is part of Dudes Dock.
//
//  Dudes Dock is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
//
//  Dudes Dock is distributed in the hope that it will be useful,
//  but WITHOUT ANY WARRANTY; without even the implied warranty of
//  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
//  GNU General Public License for more details.
//
//  You should have received a copy of the GNU General Public License
//  along with this program.  If not, see <http://www.gnu.org/licenses/>.
//

namespace DudesDock
{
	/**
	 * A workspace of a Wayland session, see {@link Workspaces}.
	 */
	public class Workspace : GLib.Object
	{
		internal void* handle;
		internal string id;
		// Told by sway, KWin tells the desktops of each window instead
		internal bool occupied = false;

		public string name { get; internal set; default = ""; }
		public bool is_active { get; internal set; default = false; }

		internal Workspace (void* handle, string id)
		{
			this.handle = handle;
			this.id = id;
		}
	}

	/**
	 * The workspaces of a Wayland session where the compositor tells them: the virtual
	 * desktops of KWin, or sway's workspaces over its IPC socket. On X11 libwnck tells
	 * them instead.
	 */
	public class Workspaces : GLib.Object
	{
		static Workspaces? instance;

		public static unowned Workspaces get_default ()
		{
			if (instance == null)
				instance = new Workspaces ();
			return instance;
		}

		/**
		 * Something changed: the workspaces, their names, the active one or their windows.
		 */
		public signal void changed ();

		/**
		 * Whether the compositor tells the workspaces.
		 */
		public bool available { get; private set; default = false; }

		/**
		 * How many rows the compositor lays the workspaces out in, 0 if it doesn't say.
		 */
		public uint rows { get; private set; default = 0U; }

		Gee.ArrayList<Workspace> workspaces = new Gee.ArrayList<Workspace> ();
		bool started = false;
		uint changed_idle = 0U;
		SwayIpc? sway = null;

		Workspaces ()
		{
		}

		/**
		 * Asks the compositor for its workspaces, which are known when this returns.
		 */
		public void start ()
		{
			if (started)
				return;
			started = true;

			available = DudesDockCompat.workspaces_start (handle_event);
			if (available) {
				Toplevels.get_default ().active_window_changed.connect (handle_windows_changed);
				return;
			}

			sway = SwayIpc.connect ();
			if (sway != null) {
				sway.changed.connect (update_sway_workspaces);
				update_sway_workspaces ();
				available = true;
			}
		}

		void update_sway_workspaces ()
		{
			var root = sway.query (SwayIpc.GET_WORKSPACES, "");
			if (root == null || root.get_node_type () != Json.NodeType.ARRAY)
				return;

			var updated = new Gee.ArrayList<Workspace> ();
			root.get_array ().foreach_element ((array, index, node) => {
				var object = node.get_object ();
				if (object == null)
					return;
				var name = object.get_string_member_with_default ("name", "");
				var workspace = new Workspace (null, name);
				workspace.name = name;
				workspace.is_active = object.get_boolean_member_with_default ("focused", false);
				var focus = (object.has_member ("focus") ? object.get_array_member ("focus") : null);
				workspace.occupied = (focus != null && focus.get_length () > 0);
				updated.add (workspace);
			});

			workspaces.clear ();
			workspaces.add_all (updated);
			changed ();
		}

		/**
		 * The workspaces in their order.
		 */
		public Gee.List<Workspace> get_workspaces ()
		{
			return workspaces.read_only_view;
		}

		public Workspace? get_active ()
		{
			foreach (var workspace in workspaces)
				if (workspace.is_active)
					return workspace;
			return null;
		}

		/**
		 * Whether windows are on the workspace, not counting those on all of them.
		 */
		public bool has_windows (Workspace workspace)
		{
			if (sway != null)
				return workspace.occupied;
			return Toplevels.get_default ().has_window_on_desktop (workspace.id);
		}

		public void activate (Workspace workspace)
		{
			if (sway != null) {
				var name = workspace.id.replace ("\\", "\\\\").replace ("\"", "\\\"");
				sway.query (SwayIpc.RUN_COMMAND, "workspace --no-auto-back-and-forth \"%s\"".printf (name));
				return;
			}
			DudesDockCompat.workspace_activate (workspace.handle);
		}

		// Windows moving to another desktop come with a done of the window
		void handle_windows_changed ()
		{
			changed ();
		}

		Workspace? find (void* handle)
		{
			foreach (var workspace in workspaces)
				if (workspace.handle == handle)
					return workspace;
			return null;
		}

		void handle_event (void* handle, DudesDockCompat.WorkspaceEvent event, string? text, uint number)
		{
			switch (event) {
			case DudesDockCompat.WorkspaceEvent.ADDED:
				var added = new Workspace (handle, text ?? "");
				workspaces.insert ((int) uint.min (number, workspaces.size), added);
				return;
			case DudesDockCompat.WorkspaceEvent.ROWS:
				rows = number;
				return;
			case DudesDockCompat.WorkspaceEvent.DONE:
				schedule_changed ();
				return;
			default:
				break;
			}

			var workspace = find (handle);
			if (workspace == null)
				return;

			switch (event) {
			case DudesDockCompat.WorkspaceEvent.NAME:
				workspace.name = text ?? "";
				break;
			case DudesDockCompat.WorkspaceEvent.ACTIVATED:
				workspace.is_active = true;
				break;
			case DudesDockCompat.WorkspaceEvent.DEACTIVATED:
				workspace.is_active = false;
				break;
			case DudesDockCompat.WorkspaceEvent.REMOVED:
				workspace.handle = null;
				workspaces.remove (workspace);
				break;
			default:
				break;
			}
			
			// KWin 5.27 sends no done after a desktop is activated
			schedule_changed ();
		}

		// Once for a batch of events
		void schedule_changed ()
		{
			if (changed_idle > 0U)
				return;
			
			changed_idle = Idle.add (() => {
				changed_idle = 0U;
				changed ();
				return false;
			});
		}
	}

	/**
	 * sway's IPC socket: one connection for queries and commands, one for the events.
	 */
	class SwayIpc : GLib.Object
	{
		public const uint32 RUN_COMMAND = 0;
		public const uint32 GET_WORKSPACES = 1;
		const uint32 SUBSCRIBE = 2;
		const string MAGIC = "i3-ipc";
		const int HEADER_SIZE = 14;
		// Far more than the workspaces and windows of any session need
		const uint32 MAX_PAYLOAD = 16 * 1024 * 1024;

		/**
		 * A workspace or a window changed.
		 */
		public signal void changed ();

		SocketConnection queries;
		SocketConnection events;
		uint changed_idle = 0U;

		public static SwayIpc? connect ()
		{
			var path = Environment.get_variable ("SWAYSOCK");
			if (path == null || path == "" || !FileUtils.test (path, FileTest.EXISTS))
				return null;

			try {
				var client = new SocketClient ();
				var address = new UnixSocketAddress (path);
				var ipc = new SwayIpc ();
				ipc.queries = client.connect (address);
				ipc.events = client.connect (address);
				send (ipc.events, SUBSCRIBE, "[\"workspace\",\"window\"]");
				receive (ipc.events);
				ipc.read_events.begin ();
				return ipc;
			} catch (Error e) {
				warning ("Can't use sway's IPC socket: %s", e.message);
				return null;
			}
		}

		static void send (SocketConnection connection, uint32 type, string payload) throws Error
		{
			// The magic string, the payload's length and the type in the machine's byte order
			uint32 header[2] = { (uint32) payload.length, type };
			uint8[] numbers = new uint8[8];
			Memory.copy (numbers, header, 8);
			var message = new ByteArray ();
			message.append (MAGIC.data);
			message.append (numbers);
			message.append (payload.data);
			size_t written;
			connection.output_stream.write_all (message.data, out written);
		}

		static uint32 read_uint32 (uint8[] header, int offset)
		{
			uint32 value = 0;
			Memory.copy (&value, &header[offset], 4);
			return value;
		}

		static uint32 payload_length (uint8[] header) throws Error
		{
			if (Memory.cmp (header, MAGIC.data, MAGIC.length) != 0)
				throw new IOError.INVALID_DATA ("not an answer of sway's IPC");
			var length = read_uint32 (header, 6);
			if (length > MAX_PAYLOAD)
				throw new IOError.INVALID_DATA ("an answer of %u bytes from sway's IPC", length);
			return length;
		}

		static string receive (SocketConnection connection) throws Error
		{
			var header = new uint8[HEADER_SIZE];
			size_t read;
			connection.input_stream.read_all (header, out read);
			if (read < HEADER_SIZE)
				throw new IOError.CLOSED ("sway closed its IPC socket");
			var payload = new uint8[payload_length (header) + 1];
			connection.input_stream.read_all (payload[0:payload.length - 1], out read);
			payload[payload.length - 1] = 0;
			return (string) payload;
		}

		/**
		 * Sends a query or command and returns sway's answer.
		 */
		public Json.Node? query (uint32 type, string payload)
		{
			try {
				send (queries, type, payload);
				var parser = new Json.Parser ();
				parser.load_from_data (receive (queries));
				return parser.get_root ();
			} catch (Error e) {
				warning ("sway's IPC socket: %s", e.message);
				return null;
			}
		}

		async void read_events ()
		{
			var header = new uint8[HEADER_SIZE];
			try {
				while (true) {
					size_t read;
					yield events.input_stream.read_all_async (header, Priority.DEFAULT, null, out read);
					if (read < HEADER_SIZE)
						return;
					var payload = new uint8[payload_length (header)];
					if (payload.length > 0)
						yield events.input_stream.read_all_async (payload, Priority.DEFAULT, null, out read);
					// Several events come together, e.g. a window moving to another workspace
					if (changed_idle == 0U)
						changed_idle = Idle.add (() => {
							changed_idle = 0U;
							changed ();
							return false;
						});
				}
			} catch (Error e) {
				warning ("sway's IPC socket: %s", e.message);
			}
		}
	}
}
