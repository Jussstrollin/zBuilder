pub const std                   = @import("std");
pub const _Arena                = std.heap.ArenaAllocator;
pub const _Allocator            = std.mem.Allocator;
pub const _Init                 = std.process.Init;
pub const _List                 = std.ArrayList;
pub const _Io                   = std.Io;
pub const _File                 = std.Io.File;
pub const _Dir                  = std.Io.Dir;
pub const _Debug                = std.debug;
pub const _wyH                  = std.hash.Wyhash;
// did a kid make this? seriously.
pub const FixedSeed: u64        = 69420;
pub const _Path                 = std.Io.Dir.path;
pub const _Dict                 = std.StringHashMap;

pub const _Page                 = std.heap.page_allocator;

pub const _Print                = std.debug.print;
pub const _AllocFmt             = std.fmt.allocPrint;
pub const _Count                = std.mem.count;
pub const _IndexOf              = std.mem.indexOf;
pub const _StartsWith           = std.mem.startsWith;
pub const _LastIndexOfScalar    = std.mem.lastIndexOfScalar;
pub const _IndexOfScalarPos     = std.mem.indexOfScalarPos;
pub const eql                   = std.mem.eql;

pub const _zlogger = @import("zLogger").Logger;
pub const _zargparser = @import("zArgParser");
pub const _zshell = @import("zShell");

pub const Tooling = struct {
    // I exist cuz why not.
    pub fn strcmp(a: []const u8, b: []const u8) bool {
        return eql(u8, a, b);
    }

    pub fn isNullOrWhitespace(str: ?[]const u8) bool {
        const s = str orelse return true;

        if (s.len == 0) return true;

        for (s) |ch| {
            if (!std.ascii.isWhitespace(ch)) return false;
        }

        return true;
    }

    pub fn sortedEql(
        comptime T: type,
        a: []T,
        b: []T,
        context: anytype,
        comptime lessThan: fn (@TypeOf(context), lhs: T, rhs: T) bool,
        comptime eqlFn: fn (lhs: T, rhs: T) bool,
    ) bool {
        if (a.len != b.len) return false;

        std.mem.sort(T, a, context, lessThan);
        std.mem.sort(T, b, context, lessThan);

        for (a, b) |lhs, rhs| {
            if (!eqlFn(lhs, rhs)) return false;
        }

        return true;
    }
};
