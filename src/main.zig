const std = @import("std");
const vaxis = @import("vaxis");
const vxfw = vaxis.vxfw;

pub const panic = vaxis.panic_handler;

pub fn main() !void {
    var dba: std.heap.DebugAllocator(.{}) = .init;
    defer _ = dba.deinit();
    const allocator = dba.allocator();

    var app: vxfw.App = try .init(allocator);
    defer app.deinit();

    var state: Model = undefined;
    state.init();

    const box: vxfw.SizedBox = .{
        .size = .{ .width = 16, .height = 16 },
        .child = state.widget(),
    };

    const center: vxfw.Center = .{
        .child = box.widget(),
    };

    try app.run(center.widget(), .{});
}

const Model = struct {
    button: vxfw.Button = .{
        .label = &.{},
        .onClick = onClick,
        .userdata = null,
    },
    bombs: [16]u16,
    revealed: [16]u16,
    state: State,

    const State = enum { start, playing, won, lost };

    fn click(self: *Model, x: u4, y: u4) ?State {
        return switch (self.state) {
            .start => .playing,
            .playing => {
                if (!self.isClickable(x, y)) return null;
                self.reveal(x, y);
                return if (self.isBomb(x, y)) .lost else .playing;
            },
            .won, .lost => null,
        };
    }

    fn bombsNeighboring(self: *const Model, x: u4, y: u4) u5 {
        const offsets: []const i8 = &.{ -1, 0, 1 };
        var ret: u5 = 0;
        for (offsets) |x_off| for (offsets) |y_off| {
            const n_x = x + x_off;
            const n_y = y + y_off;
            if (n_x < 0 or n_y < 0 or n_x >= 16 or n_y >= 16) continue;
            if (self.isBomb(@intCast(n_x), @intCast(n_y))) ret += 1;
        };
        return ret;
    }

    test bombsNeighboring {
        const model: Model = .{
            .bombs = @splat(std.math.maxInt(u16)),
            .revealed = undefined,
            .state = undefined,
        };
        const expected = 9;
        const got = model.bombsNeighboring(1, 14);
        try std.testing.expectEqual(expected, got);
        const corner = model.bombsNeighboring(0, 0);
        try std.testing.expectEqual(4, corner);
    }

    fn reveal(self: *Model, x: u4, y: u4) void {
        self.revealed[y] |= one << x;
        if (self.bombsNeighboring(x, y) != 0) return;
        const offsets: []const i8 = &.{ -1, 0, 1 };
        for (offsets) |x_off| {
            const n_x = x + x_off;
            if (n_x < 0 or n_x >= 16) continue;
            for (offsets) |y_off| {
                const n_y = y + y_off;
                if (n_y < 0 or n_y >= 16) continue;
                if (x_off == 0 and y_off == 0) continue;
                self.reveal(@intCast(n_x), @intCast(n_y));
            }
        }
    }

    pub fn init(self: *Model) void {
        var prng: std.Random.DefaultPrng = .init(@bitCast(std.time.milliTimestamp()));
        const random = prng.random();

        var buf: [256]bool = comptime init: {
            var buf: [256]bool = @splat(false);
            for (0..40) |i| buf[i] = true;
            break :init buf;
        };
        random.shuffle(bool, &buf);

        self.* = .{
            .state = .start,
            .bombs = undefined,
            .revealed = @splat(0),
            .button = .{
                .label = "this is test text",
                .onClick = onClick,
                .userdata = self,
            },
        };
        for (&self.bombs, 0..) |*ptr, i| ptr.* = row(buf[i * 16 ..][0..16]);
    }

    const one: u16 = 1;

    fn row(slice: *const [16]bool) u16 {
        var ret: u16 = 0;
        for (0..16) |i| {
            if (slice[i]) ret |= one << @intCast(i);
        }
        return ret;
    }

    fn isBomb(self: *const Model, x: u4, y: u4) bool {
        return self.bombs[y] & (one << x) != 0;
    }

    fn isClickable(self: *const Model, x: u4, y: u4) bool {
        // a 1 bit means that a tile has been opened already
        return self.revealed[y] & (one << x) == 0;
    }

    test isClickable {
        const model: Model = .{
            .bombs = @splat(0),
            .revealed = @splat(0b1010_1101_0011_1110),
            .state = .start,
        };
        const input: []const bool = &.{
            false, true,  true,  true,
            true,  true,  false, false,
            true,  false, true,  true,
            false, true,  false, true,
        };
        for (input, 0..) |expected, i| try std.testing.expectEqual(!expected, model.isClickable(@intCast(i), 0));
    }

    test isBomb {
        const model: Model = .{
            .bombs = @splat(0b1010_1101_0011_1110),
            .revealed = @splat(0),
            .state = .start,
        };
        const input: []const bool = &.{
            false, true,  true,  true,
            true,  true,  false, false,
            true,  false, true,  true,
            false, true,  false, true,
        };
        for (input, 0..) |expected, i| try std.testing.expectEqual(expected, model.isBomb(@intCast(i), 0));
    }

    test row {
        const expected: u16 = 0b1010_1101_0011_1110;
        const input: [16]bool = .{
            false, true,  true,  true,
            true,  true,  false, false,
            true,  false, true,  true,
            false, true,  false, true,
        };
        const got = row(&input);
        errdefer {
            std.log.err("exp: 0b{b}", .{expected});
            std.log.err("got: 0b{b}", .{got});
        }
        try std.testing.expectEqual(expected, got);
    }

    fn onClick(_: ?*anyopaque, _: *vxfw.EventContext) !void {
        @panic("TODO");
    }

    fn widget(self: *Model) vxfw.Widget {
        return .{
            .userdata = self,
            .eventHandler = handler,
            .drawFn = draw,
        };
    }

    fn handler(ud: *anyopaque, ctx: *vxfw.EventContext, event: vxfw.Event) !void {
        const self: *Model = @ptrCast(@alignCast(ud));
        switch (event) {
            .init, .focus_in => return ctx.requestFocus(self.button.widget()),
            .key_press => |key| {
                if (key.matches('c', .{ .ctrl = true })) {
                    ctx.quit = true;
                    return;
                }
            },
            else => {},
        }
    }

    fn draw(ud: *anyopaque, ctx: vxfw.DrawContext) error{OutOfMemory}!vxfw.Surface {
        const self: *Model = @ptrCast(@alignCast(ud));
        const size = ctx.max.size();
        const children = children: switch (self.state) {
            .start => {
                const children = try ctx.arena.alloc(vxfw.SubSurface, 2);
                const title: vxfw.Text = .{ .text = "MINESWEEPER" };
                const minesweeper: vxfw.Center = .{ .child = title.widget() };
                children[0] = .{
                    .origin = .{ .row = size.height / 2 -| 1, .col = 0 },
                    .surface = try minesweeper.draw(ctx),
                };
                const subtitle: vxfw.Text = .{ .text = "click to play" };
                const instructions: vxfw.Center = .{ .child = subtitle.widget() };
                children[1] = .{
                    .origin = .{ .row = size.height / 2 +| 1, .col = 0 },
                    .surface = try instructions.draw(ctx),
                };
                break :children children;
            },
            else => @panic("TODO"),
        };
        return .{
            .size = size,
            .widget = self.widget(),
            .buffer = &.{},
            .children = children,
        };
    }
};

test {
    _ = Model;
}

// don't fckin autofix
// don't fckin autofix
// don't fckin autofix
// don't fckin autofix
// don't fckin autofix
// don't fckin autofix
// don't fckin autofix
// don't fckin autofix
// don't fckin autofix
// don't fckin autofix
// don't fckin autofix
// don't fckin autofix
// don't fckin autofix
// don't fckin autofix
// don't fckin autofix
// don't fckin autofix
// don't fckin autofix
// don't fckin autofix
// don't fckin autofix
// don't fckin autofix
// don't fckin autofix
