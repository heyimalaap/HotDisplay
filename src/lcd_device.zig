const c = @cImport({
    @cInclude("libusb.h");
});
const std = @import("std");

const LCD_VENDOR_ID = 0x04D9;
const LCD_PRODUCT_ID = 0xFD01;
const LCD_USB_ENDPOINT = 0x02;
const LCD_USB_TIMEOUT = 0;  // 0 = No timeout
const LCD_DIM1 = 320;
const LCD_DIM2 = 170;
const LCD_CDPT = 2;         // LCD Color depth

const PacketType = enum(u8) {
    Config = 0xa1,
    BlitDraw = 0xa2,
    FullDraw = 0xa3,
};

const ConfigType = enum(u8) {
    Orientation = 0xf1,
    Heartbeat = 0xf2,
    SetTime = 0xf3,
};

pub const Orientation = enum(u8) {
    Landscape = 0x01,
    Portrait = 0x02,
};

const FullDrawState = enum(u8) {
    Start = 0xf0,
    Continue = 0xf1,
    Stop = 0xf2,
};

const SetOrientationHeader = packed struct {
    config_type: ConfigType = .Orientation,
    orientation: Orientation,
    unused: u32 = 0,
};

const HeartbeatOrSetTimeHeader = packed struct {
    config_type: ConfigType,
    hour: u8,
    minute: u8,
    second: u8,
    unused: u16 = 0,
};

const BlitDrawHeader = packed struct {
    x: u16,
    y: u16,
    width: u8,
    height: u8,
};

const FullDrawHeader = packed struct {
    state: FullDrawState,
    sequence: u8,
    offset: u16,
    length: u16,
};

const Header = packed union {
    SetOrientation: SetOrientationHeader,
    HeartbeatOrSetTime: HeartbeatOrSetTimeHeader,
    BlitDraw: BlitDrawHeader,
    FullDraw: FullDrawHeader,
};

const CommandPacket = packed struct {
    magic: u8 = 0x55,
    packet_type: PacketType,
    header: Header,
};

pub const LcdDevice = struct {
    handl: *c.struct_libusb_device_handle,
    buf: [@sizeOf(CommandPacket) + 4096]u8 = undefined,

    pub fn init() !LcdDevice {
        const ret = c.libusb_init_context(null, null, 0);
        if (ret != 0) {
            std.log.err("Failed to initialize libusb. Error code: {s}\n", .{ c.libusb_error_name(ret) });
            return error.LibUsbInitError;
        }

        const maybe_handl = c.libusb_open_device_with_vid_pid(null, LCD_VENDOR_ID, LCD_PRODUCT_ID);
        if (maybe_handl == null) {
            std.log.err("Couldn't open a handle to the LCD over USB (VID = 0x{x:0>4}, PID = 0x{x:0>4}).\n", .{ LCD_VENDOR_ID, LCD_PRODUCT_ID });
            return error.LibUsbFailedToOpenHandle;
        }

        return LcdDevice {
            .handl = maybe_handl.?
        };
    }

    pub fn deinit(self: *LcdDevice) void {
        c.libusb_close(self.handl);
        c.libusb_exit(null);
    }

    fn command_packet(self: *LcdDevice) *CommandPacket {
        return @as(*CommandPacket, @alignCast(@ptrCast(&self.buf[0])));
    }
    
    fn data(self: *LcdDevice) *[4096]u8 {
        return @as([*]u8, @ptrCast(&self.buf[@sizeOf(CommandPacket)]))[0..4096];
    }

    fn send_pkt(self: *LcdDevice) !void {
        const ret = c.libusb_interrupt_transfer(self.handl, LCD_USB_ENDPOINT, self.buf[0..], @sizeOf(CommandPacket) + 4096, null, LCD_USB_TIMEOUT);
        if (ret != 0) {
            std.log.err("Failed to send packet to the LCD over USB. Error code: {s}\n", .{ c.libusb_error_name(ret)});
            return error.LibUsbFailedTransfer;
        }
    }

    pub fn send_heartbeat(self: *LcdDevice, set_time: bool) !void {
        // TODO: Get actual time here; rn I just send 00:00:00 like a dumbass
        const pkt = self.command_packet();
        pkt.* = CommandPacket {
            .packet_type = .Config,
            .header = Header {
                .HeartbeatOrSetTime = .{
                    .config_type = if (set_time) .SetTime else .Heartbeat,
                    .hour = 0,
                    .minute = 0,
                    .second = 0,
                }
            }
        };
        try self.send_pkt();
    }

    pub fn set_orientation(self: *LcdDevice, orientation: Orientation) !void {
        const pkt = self.command_packet();
        pkt.* = CommandPacket {
            .packet_type = .Config,
            .header = Header {
                .SetOrientation = .{
                    .config_type = .Orientation,
                    .orientation = orientation,
                }
            }
        };
        try self.send_pkt();
    }

    pub fn full_draw(self: *LcdDevice, img_data: *[LCD_DIM1 * LCD_DIM2 * LCD_CDPT]u8) !void {
        const pkt = self.command_packet();
        var remaining_bytes: usize = LCD_DIM1 * LCD_DIM2 * LCD_CDPT;
        var first_pkt_sent = false;
        var state = FullDrawState.Start;
        var sequence: u8 = 1;
        var offset: usize = 0;
        while (remaining_bytes > 0) {
            const send_size = @min(4096, remaining_bytes);
            if (!first_pkt_sent) {
                first_pkt_sent = true;
            } else {
                state = if (remaining_bytes <= 4096) .Stop else .Continue;
            }
            pkt.* = CommandPacket {
                .packet_type = .FullDraw,
                .header = Header {
                    .FullDraw = .{
                        .state = state,
                        .length = send_size,
                        .sequence = sequence,
                        .offset = @as(u16, @intCast(offset & 0xffff)),
                    }
                }
            };
            @memcpy(self.data()[0..send_size], img_data[offset..offset+send_size]);
            try self.send_pkt();

            remaining_bytes -= send_size;
            sequence += 1;
            offset += send_size;
        }
    }

    pub fn blit(_: *LcdDevice) !void {
    }
};

