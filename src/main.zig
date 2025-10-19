const std = @import("std");
const c = @cImport({
    @cInclude("libusb.h");
});

pub fn main() !void {
    const ret = c.libusb_init_context(null, null, 0);
    if (ret != 0) {
        return error.LibusbInitError;
    }

    std.debug.print("Hello! You got zig to play nice with libusb!!!", .{});

    c.libusb_exit(null);
}
