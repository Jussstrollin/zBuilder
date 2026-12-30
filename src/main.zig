const _Defines = @import("defines.zig");

pub fn main(init: _Defines._Init) !void {
    const arena = init.arena;
    const allocator = arena.allocator();

    const ioInstance = init.io;
    const cwd = _Defines._Dir.cwd();
    const environ = init.minimal.environ;
    const rawArgs = try init.minimal.args.toSlice(allocator);

    const lgr = try _Defines._zlogger.init(
        ioInstance,
        environ,
        cwd,
        "zBuilder.log",
        .Overwrite,
        .{
            .mirrorToStdErr = false
        },
    );
    defer lgr.end() catch {};

    const shell = try _Defines._zshell.Shell.init(
        ioInstance,
        environ,
        cwd,
        init.arena
    );
    errdefer shell.end();

    const argparser = try _Defines._zargparser.ArgParser.init(
        arena,
    );
    const args = try argparser.parse(rawArgs);

    var root: ?[]const u8 = null;
    var script: ?[]const u8 = null;
    var rawDirs: ?[]const u8 = null;
    var dirs: ?[]const []const u8 = null;
    var pollInterval: u32 = 3;

    if (args.doesShortOptionExists('h') or
        args.getLongOption("help") != null or
        args.longOptions.len <= 2) {
        printHelp();
        return;
    }

    for (args.longOptions) |longOption| {
        if (_Defines.Tooling.strcmp(longOption.option, "Root")) {
            root = longOption.value orelse {
                _Defines._Print(
                    "Please add absolute path to project root! \n",
                    .{}
                );
                printHelp();
                return;
            };
            continue;
        }

        if (_Defines.Tooling.strcmp(longOption.option, "Script")) {
            script = longOption.value orelse {
                _Defines._Print(
                    "Please add absolute path to project compile script! \n",
                    .{}
                );
                printHelp();
                return;
            };
            continue;
        }

        if (_Defines.Tooling.strcmp(longOption.option, "Directories")) {
            rawDirs = longOption.value orelse {
                _Defines._Print(
                    "Please provide the directories to be watched!",
                    .{}
                );
                printHelp();
                return;
            };
            continue;
        }

        if (_Defines.Tooling.strcmp(longOption.option, "Interval")) {
            if (longOption.value == null) {
                _Defines._Print(
                    "Please provide a value!", 
                    .{}
                );
                printHelp();
                return;
            }
            pollInterval = _Defines.std.fmt.parseInt(u32, longOption.value.?, 10) catch |err| {
                _Defines._Print("{s} is an invalid Interval value! : {s}", 
                    .{longOption.value.?, @errorName(err)},
                );
                printHelp();
                return;
            };
            continue;
        }

        _Defines._Print("Unknown LongOption : {s} \n", .{longOption.option});
        printHelp();
        return;
    }

    const dirExists = try shell.sh("stat '{s}'", .{root.?}, .{});
    if (!dirExists.isSuccess()) {
        _Defines._Print(
            "{s} does not exists or cannot be accessed! \n",
            .{root.?}
        );
        return;
    }
    
    const scriptExists = try shell.sh("stat '{s}'", .{script.?}, .{});
    if (!scriptExists.isSuccess()) {
        _Defines._Print("{s} does not exists or cannot be accessed! \n",
            .{script.?}
        );
        return;
    }

    const scriptExecutable = try shell.sh("/usr/bin/test -x '{s}'", .{script.?}, .{});
    if (!scriptExecutable.isSuccess()) {
        _Defines._Print(
            "{s} is not executable!",
            .{script.?}
        );
        return;
    }
    
    var it = _Defines.std.mem.tokenizeScalar(u8, rawDirs.?, ' ');
    {
        var builder = _Defines._List([]const u8).empty;
        while(it.next()) |e| {
            const path = try _Defines._Path.join(
                allocator,
                &.{root.?, e}
            );
            try builder.append(allocator, path);
        }

        dirs = try builder.toOwnedSlice(allocator);
    }


    for (dirs.?) |dir| {
        const stat = try shell.sh("stat '{s}'", .{dir}, .{});
        if (!stat.isSuccess()) {
            _Defines._Print(
                "{s} does not exists or cannot be accessed!",
                .{dir}
            );
            return;
        }
    }

    var builder = try zBuilder.init(
        arena,
        init.gpa,
        lgr.handle(), 
        shell.handle(),
        ioInstance,
        dirs.?,
        root.?, 
        script.?,
    );
    defer builder.kill();

    try printStdout(ioInstance, "watching....\n\npress ctrl+c to exit\n", .{});

    while (true) {
        const sleepDuration = _Defines._Io.Duration.fromSeconds(@as(i64, pollInterval));
        try _Defines._Io.sleep(ioInstance, sleepDuration, .awake);

        switch (try builder.detectChange()) {
            .Changed => |c| {
                try printStdout(ioInstance, "\x1b[2J\x1b[H", .{});
                try printStdout(ioInstance, "\nFound Change!\n | File: {s}\n | Type: {s}\n\nBuilding..\n", .{ c.offendingFileAbsPath, @tagName(c.ChangeType) });

                const r = try shell.handle().sh(
                    "'{s}'",
                    .{builder.compScriptAbsPath},
                    .{ .stdout = .pipe, .stderr = .pipe },
                );

                if (r.isSuccess()) {
                    try printStdout(ioInstance, "\n >> Success! << \n", .{});
                } else {
                    try printStdout(ioInstance, "\n >> Failed! << \n\n{s}{s}\n", .{ r.stdout, r.stderr });
                }
            },
            .Retained => {},
        }
    }
}

fn printHelp() void {
    const msg =
        \\ [zBuild]-------------------------------------------------------
        \\  An automatic source-file-watcher and builder.
        \\  you provide where the project is, it watches it and executes your provided script.sh
        \\ [Flags Required]-----------------------------------------------
        \\  --Root="abs/path/to/project/root"   | Point to the absolute path to the root of the project.
        \\  --Script="abs/path/to/script"       | What will be executed if a change is detected.
        \\  --Directories="x y z"               | SubSirectories in root that will be watched (relative to root).
        \\                                      +-- space separated, for example:
        \\                                      |   --Directories="src lib mods"
        \\                                      |   Will scan for Root/src/ Root/lib/ Root/mods recursively
        \\ 
        \\ [Optional]-----------------------------------------------------
        \\  --Interval="<u32>"                  | Sets the scan interval as seconds. Default: 3s 
        \\  -h or --help                        | Prints this help message.
        \\
        ;

    _Defines._Print("{s}", .{msg});
}

fn printStdout(io: _Defines._Io, comptime fmt: []const u8, args: anytype) !void {
    var buffer: [4096]u8 = undefined;
    var stdout_writer = _Defines._File.stdout().writerStreaming(io, &buffer);
    try stdout_writer.interface.print(fmt, args);
    try stdout_writer.interface.flush();
}

pub const zBuilder = struct {
    arena:              *_Defines._Arena,
    snapshotAllocator:  _Defines._Allocator,
    lgr:                _Defines._zlogger.Handle,
    shell:              _Defines._zshell.Shell.Handle,

    ioInstance:         _Defines._Io,
    rootAbsPath:        []const u8,
    compScriptAbsPath:  []const u8,
    dirs:               []const []const u8,

    badEntries:         _Defines._List([]const u8),

    rootDirHandle:      ?_Defines._Dir = null,
    dirsHandle:         ?[]_Defines._Dir = null,

    lastFiles:          _Defines._Dict(Data.fileEntry),
    firstRun:           bool = true,
    
    const maxFileSizeByte: u64 = 1024 * 1024; // 1Mib

    pub const Data = struct {
        pub const fileEntry = struct {
            filePathAbs:            []const u8,
            fileHash:               u64,
            size:                   u64,
        };

        pub const ChangeType = enum {
            FileRemoved,
            FileAdded,
            FileEdited
        };
        // note that this will only report what triggered it
        // and not ALL things that changed.
        pub const ChangedReport = struct {
            offendingFileAbsPath:   []const u8,
            ChangeType:             ChangeType,
        };

        pub const Result = union(enum) {
            Changed:                ChangedReport,
            Retained:               void,
        };
    };

    pub fn init(
        arena: *_Defines._Arena,
        allocator: _Defines._Allocator,
        logger: _Defines._zlogger.Handle,
        shell: _Defines._zshell.Shell.Handle,
        ioInstance: _Defines._Io,
        dirs: []const []const u8,
        rootAbsPath: []const u8,
        compScriptAbsPath: []const u8,
    ) !*zBuilder {
        const a_allocator = arena.allocator();

        const b = try a_allocator.create(zBuilder);

        b.* = zBuilder {
            .arena = arena,
            .snapshotAllocator = allocator,
            .lgr = logger,
            .shell = shell,
            .rootAbsPath = rootAbsPath,
            .dirs = dirs,
            .compScriptAbsPath = compScriptAbsPath,
            .ioInstance = ioInstance,
            .lastFiles = .init(allocator),
            .badEntries = .empty,
        };


        const joined = try _Defines.std.mem.join(a_allocator, "\n", dirs);
        defer a_allocator.free(joined);
        try logger.log("Made builder.. \nroot = {s}\ncompScript = {s}\nSearches :\n{s}",
            .{
                rootAbsPath,
                compScriptAbsPath,
                joined,
            }
        );

        return b;
    }

    pub fn kill(self: *zBuilder) void {
        if (self.rootDirHandle) |dir| {
            dir.close(self.ioInstance);
        }
        if (self.dirsHandle) |dirs| {
            for (dirs) |d| {
                d.close(self.ioInstance);
            }
        }

        var kit = self.lastFiles.keyIterator();
        while (kit.next()) |key| {
            self.snapshotAllocator.free(key.*);
        }
        self.lastFiles.deinit();
    }

    /// builds the file list if first run.
    /// checks if a new file is added or a file was edited.
    /// returns a Changed info
    pub fn detectChange(self: *zBuilder) !Data.Result {
        const a = self.arena.allocator();

        if (self.rootDirHandle == null)
            try self.openRootDir();
        if (self.dirsHandle == null)
            try self.openDirs();

        if (self.firstRun) {
            self.lastFiles = try self.getEntries();
            self.firstRun = false;
            return .Retained;
        }

        const present = try self.getEntries();
        const last = self.lastFiles;
        defer {
            var Kit = self.lastFiles.keyIterator();
            while (Kit.next()) |key| { self.snapshotAllocator.free(key.*); }
            self.lastFiles.deinit();
            self.lastFiles = present;
        }

        var Pit = present.iterator();
        while (Pit.next()) |entry| {
            const key = entry.key_ptr.*;
            const presentEntry = entry.value_ptr.*;
            const lastEntry = last.get(key) orelse {
                return .{ .Changed = .{
                    .offendingFileAbsPath = try a.dupe(u8, key),
                    .ChangeType = .FileAdded,
                }};
            };
            if (presentEntry.fileHash != lastEntry.fileHash) {
                return .{ .Changed = .{
                    .offendingFileAbsPath = try a.dupe(u8, key),
                    .ChangeType = .FileEdited,
                }};
            }
        }

        var Lit = last.iterator();
        while (Lit.next()) |entry| {
            const key = entry.key_ptr.*;
            if (!present.contains(key)) {
                return .{ .Changed = .{
                    .offendingFileAbsPath = try a.dupe(u8, key),
                    .ChangeType = .FileRemoved,
                }};
            }
        }


        return .Retained;
    }

    fn rememberBad(self: *zBuilder, path: []const u8) !void {
        const a = self.arena.allocator();
        try self.badEntries.append(a, try a.dupe(u8, path));
    }

    fn getEntries(self: *zBuilder) !_Defines._Dict(Data.fileEntry) {
        var tmp_arena = _Defines._Arena.init(_Defines._Page);
        defer tmp_arena.deinit();
        const tmp_a = tmp_arena.allocator();

        var dict = _Defines._Dict(Data.fileEntry).init(self.snapshotAllocator);

        for (self.dirsHandle.?) |dir| {
            var dirWalker = try dir.walk(tmp_a);
            defer dirWalker.deinit();

            const currentDirAbsPath = try dir.realPathFileAlloc(
                self.ioInstance,
                ".",
                tmp_a
            );

            while (try dirWalker.next(self.ioInstance)) |e| {
                if (e.kind != .file)
                    continue;

                const checkPath = try _Defines._Path.join(
                    tmp_a,
                    &.{ currentDirAbsPath, e.path },
                );

                var bad = false;
                for (self.badEntries.items) |bad_path| {
                    if (_Defines.Tooling.strcmp(bad_path, checkPath)) {
                        bad = true;
                        break;
                    }
                }
                if (bad)
                    continue;

                const file = _Defines._Dir.openFileAbsolute(
                    self.ioInstance,
                    checkPath,
                    .{}
                ) catch |err| {
                    try self.lgr.warn(
                        "could not open {s}: {s}, marking bad",
                        .{ checkPath, @errorName(err) }
                    );
                    try self.rememberBad(checkPath);
                    continue;
                };
                defer file.close(self.ioInstance);

                const fileStat = file.stat(self.ioInstance) catch |err| {
                    try self.lgr.warn(
                        "could not stat {s}: {s}, marking bad",
                        .{ checkPath, @errorName(err) }
                    );
                    try self.rememberBad(checkPath);
                    continue;
                };

                if (fileStat.size > maxFileSizeByte) {
                    try self.lgr.debug(
                        "Skipped {s}, file size {d} greater than {d}, marked bad",
                        .{ checkPath, fileStat.size, maxFileSizeByte }
                    );
                    try self.rememberBad(checkPath);
                    continue;
                }

                var fileContentBuf: [maxFileSizeByte]u8 = undefined;
                const n = file.readPositionalAll(
                    self.ioInstance,
                    fileContentBuf[0..],
                    0,
                ) catch |err| {
                    try self.lgr.warn(
                        "could not read {s}: {s}, marking bad",
                        .{ checkPath, @errorName(err) }
                    );
                    try self.rememberBad(checkPath);
                    continue;
                };
                const fileHash = _Defines._wyH.hash(
                    _Defines.FixedSeed,
                    fileContentBuf[0..n],
                );

                const absPath = try _Defines._Path.join(
                    self.snapshotAllocator,
                    &.{ currentDirAbsPath, e.path },
                );
                try dict.put(
                    absPath,
                    .{
                        .filePathAbs = absPath,
                        .fileHash = fileHash,
                        .size = @intCast(n),
                    },
                );
            }
        }

        return dict;
    }

    pub fn DumpEntry(self: *zBuilder) !void { 
        if (self.rootDirHandle == null)
            try self.openRootDir();


        if (self.dirsHandle == null)
            try self.openDirs();

        const entries = try self.getEntries();
        var it = entries.iterator();
        while (it.next()) |e| {
            const file = e.value_ptr.*;
            try self.lgr.debug("\n{s}\n{d}\n{d}", .{file.filePathAbs, file.fileHash, file.size});
        }
    }

    fn openRootDir(self: *zBuilder) !void {
        if (self.rootDirHandle == null) {
            self.rootDirHandle = _Defines._Dir.openDirAbsolute(
                self.ioInstance, 
                self.rootAbsPath, 
                .{
                    .follow_symlinks = true,
                    .iterate = true,
                }
            ) catch |err| {
                const msg = try _Defines._AllocFmt(
                    self.arena.allocator(),
                    "Error! cannot open root dir due to : {s}",
                    .{@errorName(err)}
                );
                try self.lgr.err("{s}", .{msg});
                @panic(msg);
            };
        }
    }

    fn openDirs(self: *zBuilder) !void {
        const a = self.arena.allocator();
        if (self.rootDirHandle == null)
            try self.openRootDir();

        if (self.dirsHandle == null) {
            var dirs = _Defines._List(_Defines._Dir).empty;
            for (self.dirs) |dirPath| {
                const dir = _Defines._Dir.openDirAbsolute(
                    self.ioInstance,
                    dirPath,
                    .{
                        .follow_symlinks = true,
                        .iterate = true,
                    },
                ) catch |err| {
                    const msg = try _Defines._AllocFmt(a, "Error! Cannot open sub_dir due to : {s}", .{@errorName(err)});
                    try self.lgr.err("{s}", .{msg});
                    @panic(msg);
                };
                try dirs.append(a, dir);
            }
            self.dirsHandle = try dirs.toOwnedSlice(a);
        }
    }

    fn isFileValid(self: *const zBuilder, file: _Defines._File) !bool {
        const stat = try file.stat(self.ioInstance);

        if (stat.size >= maxFileSizeByte)
            return false;

        return true;
    }
};

fn makeTestBuilder(
    arena: *_Defines._Arena,
    io: _Defines._Io,
    dirs: []const []const u8,
) !zBuilder {
    const a = arena.allocator();
    const dir_handles = try a.alloc(_Defines._Dir, dirs.len);

    for (dirs, 0..) |path, i| {
        dir_handles[i] = try _Defines._Dir.openDirAbsolute(
            io,
            path,
            .{
                .follow_symlinks = true,
                .iterate = true,
            },
        );
    }

    return .{
        .arena = arena,
        .lgr = undefined,
        .shell = undefined,
        .ioInstance = io,
        .rootAbsPath = "unused",
        .compScriptAbsPath = "unused",
        .dirs = dirs,
        .dirsHandle = dir_handles,
        .badEntries = .empty,
        .snapshotAllocator = a,
        .lastFiles = .init(a),
    };
}

fn expectRetained(result: zBuilder.Data.Result) !void {
    switch (result) {
        .Retained => {},
        .Changed => return error.TestExpectedRetained,
    }
}

fn expectChanged(
    result: zBuilder.Data.Result,
    comptime change_type: zBuilder.Data.ChangeType,
    path: []const u8,
) !void {
    switch (result) {
        .Changed => |c| {
            try _Defines.std.testing.expectEqual(change_type, c.ChangeType);
            try _Defines.std.testing.expect(_Defines.eql(u8, path, c.offendingFileAbsPath));
        },
        .Retained => return error.TestExpectedChanged,
    }
}

test "getEntries scans watched directories" {
    const io = _Defines.std.testing.io;
    const expect = _Defines.std.testing.expect;
    const expectEqual = _Defines.std.testing.expectEqual;

    var arena_state = _Defines._Arena.init(_Defines.std.testing.allocator);
    defer arena_state.deinit();
    const arena = &arena_state;
    const a = arena.allocator();

    var tmp = _Defines.std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.createDirPath(io, "src");
    try tmp.dir.createDirPath(io, "inc");
    try tmp.dir.createDirPath(io, "empty");

    const src_dir = try tmp.dir.realPathFileAlloc(io, "src", a);
    const inc_dir = try tmp.dir.realPathFileAlloc(io, "inc", a);
    const empty_dir = try tmp.dir.realPathFileAlloc(io, "empty", a);
    const dir_list = [_][]const u8{ src_dir, inc_dir, empty_dir };

    var zb = try makeTestBuilder(arena, io, &dir_list);
    defer zb.kill();

    {
        const entries = try zb.getEntries();
        try expectEqual(0, entries.count());
    }

    try tmp.dir.writeFile(io, .{ .sub_path = "src/file1.txt", .data = "alpha" });
    try tmp.dir.writeFile(io, .{ .sub_path = "src/file2.txt", .data = "beta" });
    try tmp.dir.writeFile(io, .{ .sub_path = "inc/file1.txt", .data = "gamma" });

    const src_file1 = try _Defines._Path.join(a, &.{ src_dir, "file1.txt" });
    const src_file2 = try _Defines._Path.join(a, &.{ src_dir, "file2.txt" });
    const inc_file1 = try _Defines._Path.join(a, &.{ inc_dir, "file1.txt" });

    {
        const entries = try zb.getEntries();
        try expectEqual(3, entries.count());

        const src_entry = entries.get(src_file1) orelse return error.TestUnexpectedResult;
        try expectEqual(_Defines._wyH.hash(_Defines.FixedSeed, "alpha"), src_entry.fileHash);
        try expectEqual(@as(u64, 5), src_entry.size);

        try expect(entries.contains(src_file2));
        try expect(entries.contains(inc_file1));
    }

    try tmp.dir.writeFile(io, .{ .sub_path = "src/file3.txt", .data = "delta" });
    const src_file3 = try _Defines._Path.join(a, &.{ src_dir, "file3.txt" });

    {
        const entries = try zb.getEntries();
        try expectEqual(4, entries.count());
        try expect(entries.contains(src_file3));
    }

    try tmp.dir.deleteFile(io, "inc/file1.txt");

    {
        const entries = try zb.getEntries();
        try expectEqual(3, entries.count());
        try expect(!entries.contains(inc_file1));
        try expect(entries.contains(src_file3));
    }

    try tmp.dir.deleteFile(io, "src/file1.txt");
    try tmp.dir.deleteFile(io, "src/file2.txt");
    try tmp.dir.deleteFile(io, "src/file3.txt");

    {
        const entries = try zb.getEntries();
        try expectEqual(0, entries.count());
    }
}

test "detectChange reports filesystem events" {
    const io = _Defines.std.testing.io;
    const expect = _Defines.std.testing.expect;
    const expectEqual = _Defines.std.testing.expectEqual;

    var arena_state = _Defines._Arena.init(_Defines.std.testing.allocator);
    defer arena_state.deinit();
    const arena = &arena_state;
    const a = arena.allocator();

    var tmp = _Defines.std.testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.createDirPath(io, "src");
    try tmp.dir.createDirPath(io, "inc");

    const src_dir = try tmp.dir.realPathFileAlloc(io, "src", a);
    const inc_dir = try tmp.dir.realPathFileAlloc(io, "inc", a);
    const dir_list = [_][]const u8{ src_dir, inc_dir };

    var zb = try makeTestBuilder(arena, io, &dir_list);
    defer zb.kill();
    zb.rootAbsPath = try tmp.dir.realPathFileAlloc(io, ".", a);

    try tmp.dir.writeFile(io, .{ .sub_path = "src/main.zig", .data = "pub fn main() void {}" });
    try tmp.dir.writeFile(io, .{ .sub_path = "src/util.zig", .data = "pub fn util() void {}" });
    try tmp.dir.writeFile(io, .{ .sub_path = "inc/common.h", .data = "#define COMMON 1\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = "inc/extra.h", .data = "#define EXTRA 1\n" });

    try expectRetained(try zb.detectChange());
    try expectEqual(4, zb.lastFiles.count());

    try tmp.dir.writeFile(io, .{ .sub_path = "src/new.zig", .data = "pub fn new() void {}" });
    const added_path = try _Defines._Path.join(a, &.{ src_dir, "new.zig" });
    try expectChanged(try zb.detectChange(), .FileAdded, added_path);

    try tmp.dir.writeFile(io, .{ .sub_path = "src/util.zig", .data = "pub fn util() i32 { return 1; }" });
    const edited_path = try _Defines._Path.join(a, &.{ src_dir, "util.zig" });
    try expectChanged(try zb.detectChange(), .FileEdited, edited_path);

    try _Defines._Dir.rename(tmp.dir, "inc/common.h", tmp.dir, "src/common.h", io);
    const moved_new_path = try _Defines._Path.join(a, &.{ src_dir, "common.h" });
    const moved_old_path = try _Defines._Path.join(a, &.{ inc_dir, "common.h" });
    try expectChanged(try zb.detectChange(), .FileAdded, moved_new_path);
    try expect(zb.lastFiles.contains(moved_new_path));
    try expect(!zb.lastFiles.contains(moved_old_path));

    try tmp.dir.deleteFile(io, "inc/extra.h");
    const removed_path = try _Defines._Path.join(a, &.{ inc_dir, "extra.h" });
    try expectChanged(try zb.detectChange(), .FileRemoved, removed_path);

    try expectRetained(try zb.detectChange());
}
