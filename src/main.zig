const std = @import("std");
const raylib = @import("raylib");
const raygui = @import("raygui");

const Vec2 = @Vector(2, f32);
const Node = struct {
    /// `null` means it's the root
    parent: ?*const Node,
    pos: Vec2,
    vel: Vec2 = .{ 0.0, 0.0 },
    acc: Vec2 = .{ 0.0, 0.0 },

    /// asserts `node` has a parent
    pub fn physicsStep(node: *Node, dt: f32, desired_len: f32, friction_strength: f32) void {
        @setFloatMode(.optimized);

        // root should not compute physics
        std.debug.assert(node.parent != null);

        const dt_vec: Vec2 = @splat(dt);
        node.vel += node.acc * dt_vec;
        node.pos += node.vel * dt_vec;
        node.vel /= @splat(friction_strength);

        if (node.parent) |parent| {
            const diff = node.pos - parent.pos;

            const len = @sqrt(@reduce(.Add, diff * diff));
            const len_vec: Vec2 = @splat(len);
            const norm_diff = diff / len_vec;

            const desired_len_vec: Vec2 = @splat(desired_len);
            const desired_diff = norm_diff * desired_len_vec;

            node.pos = parent.pos + desired_diff;
        }
    }
};

pub fn main() !void {
    @setFloatMode(.optimized);

    const gpa = std.heap.smp_allocator;

    raylib.initWindow(960, 720, "tree_vis");
    defer raylib.closeWindow();
    raylib.setTargetFPS(60);

    var random = std.Random.DefaultPrng.init(@truncate(@abs(std.time.timestamp())));
    const rand = random.random();
    _ = rand;

    // vertical force up/down
    const gravity: f32 = 0.0;
    // exact length of node from parent
    const desired_len: f32 = 1.0;
    // F = r_s / d^2
    const repel_strength: f32 = 1.0;
    // v /= f_s
    const friction_strength: f32 = 1.0;

    var nodes: std.ArrayList(Node) = try .initCapacity(gpa, 5);
    defer nodes.deinit(gpa);
    nodes.appendAssumeCapacity(.{
        .parent = null,
        .pos = .{ 0.0, 0.0 },
    });
    nodes.appendAssumeCapacity(.{
        .parent = &nodes.items[0],
        .pos = .{ 1.0, 0.0 },
    });
    nodes.appendAssumeCapacity(.{
        .parent = &nodes.items[0],
        .pos = .{ 0.0, 1.0 },
    });
    nodes.appendAssumeCapacity(.{
        .parent = &nodes.items[0],
        .pos = .{ -1.0, 0.0 },
    });
    nodes.appendAssumeCapacity(.{
        .parent = &nodes.items[0],
        .pos = .{ -1.0, -1.0 },
    });

    while (!raylib.windowShouldClose()) {
        const dt = raylib.getFrameTime();

        for (nodes.items[1..]) |*n| {
            n.acc = .{ 0.0, gravity };
            for (nodes.items) |m| {
                if (@reduce(.And, m.pos == n.pos)) continue;
                const diff = n.pos - m.pos;
                const len = @sqrt(@reduce(.Add, diff * diff));
                const len_vec: Vec2 = @splat(len);
                const norm_diff = diff / len_vec;
                const r_s_vec: Vec2 = @splat(repel_strength);
                n.acc += norm_diff * r_s_vec / (len_vec * len_vec);
            }
            n.physicsStep(dt, desired_len, friction_strength);
        }

        { // drawing related
            // figure out needed dimensions
            var min_x: f32 = 0.0;
            var max_x: f32 = 0.0;
            var min_y: f32 = 0.0;
            var max_y: f32 = 0.0;
            for (nodes.items[1..]) |node| {
                if (node.pos[0] < min_x) {
                    min_x = node.pos[0];
                } else if (node.pos[0] > max_x) {
                    max_x = node.pos[0];
                }
                if (node.pos[1] < min_y) {
                    min_y = node.pos[1];
                } else if (node.pos[1] > max_y) {
                    max_y = node.pos[1];
                }
            }
            min_x -= 1.0;
            max_x += 1.0;
            min_y -= 1.0;
            max_y += 1.0;
            {
                const range_x = max_x - min_x;
                const range_y = max_y - min_y;
                if (range_x > range_y) {
                    min_y *= range_x / range_y;
                    max_y *= range_x / range_y;
                } else {
                    min_x *= range_y / range_x;
                    max_x *= range_y / range_x;
                }
            }
            const range_x = max_x - min_x;
            const range_y = max_y - min_y;

            raylib.beginDrawing();
            raylib.clearBackground(.black);
            {
                for (nodes.items[1..]) |node| {
                    const parent = node.parent.?;
                    raylib.drawLine(
                        10 + @as(i32, @intFromFloat(700.0 * (node.pos[0] - min_x) / range_x)),
                        10 + @as(i32, @intFromFloat(700.0 * (node.pos[1] - min_y) / range_y)),
                        10 + @as(i32, @intFromFloat(700.0 * (parent.pos[0] - min_x) / range_x)),
                        10 + @as(i32, @intFromFloat(700.0 * (parent.pos[1] - min_y) / range_y)),
                        .white,
                    );
                    raylib.drawCircle(
                        10 + @as(i32, @intFromFloat(700.0 * (node.pos[0] - min_x) / range_x)),
                        10 + @as(i32, @intFromFloat(700.0 * (node.pos[1] - min_y) / range_y)),
                        2.0,
                        .green,
                    );
                }
            }
            {
                const root_node = nodes.items[0];
                raylib.drawCircle(
                    10 + @as(i32, @intFromFloat(700.0 * (root_node.pos[0] - min_x) / range_x)),
                    10 + @as(i32, @intFromFloat(700.0 * (root_node.pos[1] - min_y) / range_y)),
                    2.0,
                    .red,
                );
            }
            raylib.endDrawing();
        }
    }
}
