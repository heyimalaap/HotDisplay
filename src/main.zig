const std = @import("std");
const lcd = @import("lcd_device.zig");

pub fn main() !void {
    var dev = try lcd.LcdDevice.init();
    defer dev.deinit();

    var buf: [320 * 170 * 2]u8 = undefined;
    @memset(buf[0..], 0xff);

    std.debug.print("LCD Device abstraction worked?", .{});
    try dev.set_orientation(.Landscape);
    while (true) {
        try dev.send_heartbeat(false);
        try dev.full_draw(buf);
        std.Thread.sleep(500 * 1000);
    }
}
