const std = @import("std");

const mantra = @import("mantra");

pub const devices = @import("device/devices.zig");
pub const event = @import("device/event.zig");

const assert = std.debug.assert;

const Direction = mantra.Direction;
const Id = mantra.Device.Id;
const PlatformError = mantra.PlatformError;
const RequestError = mantra.RequestError;

const limits = mantra.limits;

pub fn DeviceType(comptime Mixer: type) type {
    return struct {
        id: Id,
        mixer: *Mixer,

        const Device = @This();

        pub fn init(mixer: *Mixer, id: Id) Device {
            assert(id.is_valid());

            return Device{ .id = id, .mixer = mixer };
        }

        pub fn default_of(mixer: *Mixer, direction: Direction) error{DefaultUnavailable}!Id {
            const id = mixer.default(direction) catch return error.DefaultUnavailable;

            assert(id.is_valid());

            return id;
        }

        pub fn get_volume(device: *const Device) f32 {
            const result = device.mixer.get_volume(&device.id) catch limits.volume_fraction_min;

            assert(result >= limits.volume_fraction_min);
            assert(result <= limits.volume_fraction_max);

            return result;
        }

        pub fn is_default(device: *const Device) bool {
            const current = default_of(device.mixer, device.id.direction) catch |err| switch (err) {
                error.DefaultUnavailable => return false,
            };

            return current.eql(&device.id);
        }

        pub fn is_muted(device: *const Device) (PlatformError || RequestError)!bool {
            return try device.mixer.is_muted(&device.id);
        }

        pub fn mute(device: *Device) (PlatformError || RequestError)!void {
            try device.mixer.mute(&device.id);
        }

        pub fn set_as_default(device: *Device) (PlatformError || RequestError)!void {
            try device.mixer.set_default(&device.id);
        }

        pub fn set_volume(device: *Device, level: f32) (PlatformError || RequestError)!void {
            assert(level >= limits.volume_fraction_min);
            assert(level <= limits.volume_fraction_max);

            try device.mixer.set_volume(&device.id, level);
        }

        pub fn unmute(device: *Device) (PlatformError || RequestError)!void {
            try device.mixer.unmute(&device.id);
        }
    };
}

const testing = std.testing;

const Fakes = @import("fakes.zig");

test DeviceType {
    var mixer: Fakes.Mixer = undefined;

    try mixer.init(.{});
    defer mixer.deinit();

    var list = mantra.Device.List.init();

    try mixer.enumerate(&list, .capture);
    try testing.expect(!list.is_empty());

    var device = DeviceType(Fakes.Mixer).init(&mixer, list.slice()[0].id);

    try device.mute();
    try testing.expect(try device.is_muted());

    try device.unmute();
    try testing.expect(!try device.is_muted());
    try testing.expectEqual(mantra.Direction.capture, device.id.direction);
}
