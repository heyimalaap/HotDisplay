const std = @import("std");
const lcd = @import("lcd_device.zig");

pub fn main() !void {
    var dev = try lcd.LcdDevice.init();
    defer dev.deinit();

    var buf: [320 * 170]u16 = undefined;
    var t: usize = 0;

    std.debug.print("LCD Device abstraction worked?", .{});
    try dev.set_orientation(.Landscape);
    while (true) {
        @memset(buf[0..], 0b0000000000011111);
        for (0..320) |i| {
            for (0..170) |j| {
                const x = i + t;
                const y = j + t;
                if ((x / 30) % 2 == (y / 30) % 2) {
                    buf[j * 320 + i] = 0b0000011111100000;
                }
            }
        }
        t += 5;
        try dev.send_heartbeat(false);
        try dev.full_draw(@as([*]u8, @ptrCast(@alignCast(&buf[0])))[0..(320 * 170 * 2)]);
        std.Thread.sleep(500 * 1000);
    }
}
