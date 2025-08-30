const std = @import("std");
const raylib = @import("raylib");
const raygui = @import("raygui");

const Vec2 = @Vector(2, f32);
const Node = struct {
    /// `null` means it's the root
    parent_id: ?usize,
    /// how many nodes this one is from the root
    depth: usize,
    pos: Vec2,
    vel: Vec2 = .{ 0.0, 0.0 },
    acc: Vec2 = .{ 0.0, 0.0 },

    /// asserts `node` has a parent
    pub fn physicsStep(node: *Node, nodes: []const Node, dt: f32, desired_len: f32, friction_strength: f32) void {
        @setFloatMode(.optimized);

        // root should not compute physics
        std.debug.assert(node.parent_id != null);

        const dt_vec: Vec2 = @splat(dt);
        node.vel += node.acc * dt_vec;
        node.pos += node.vel * dt_vec;
        node.vel /= @splat(friction_strength);

        if (node.parent_id) |parent_id| {
            const parent = nodes[parent_id];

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

    // vertical force up/down
    var gravity: f32 = 0.0;
    // exact length of node from parent
    var desired_len: f32 = 1.0;
    // F = r_s / d^2
    var repel_strength: f32 = 1.0;
    // v /= f_s
    var friction_strength: f32 = 1.2;

    var nodes: std.ArrayList(Node) = try .initCapacity(gpa, 1);
    defer nodes.deinit(gpa);
    nodes.appendAssumeCapacity(.{
        .parent_id = null,
        .depth = 0,
        .pos = .{ 0.0, 0.0 },
    });

    while (!raylib.windowShouldClose()) {
        const dt = raylib.getFrameTime();

        if (raylib.isKeyPressed(.r)) {
            if (raylib.isKeyDown(.left_shift) or raylib.isKeyDown(.right_shift)) {
                nodes.deinit(gpa);
                nodes = try .initCapacity(gpa, 1);
                nodes.appendAssumeCapacity(.{
                    .parent_id = null,
                    .depth = 0,
                    .pos = .{ 0.0, 0.0 },
                });
            } else {
                for (nodes.items[1..]) |*node| {
                    const parent = nodes.items[node.parent_id.?];
                    node.pos = .{
                        parent.pos[0] + rand.float(f32) * 2.0 - 1.0,
                        parent.pos[1] + rand.float(f32) * 2.0 - 1.0,
                    };
                }
            }
        }
        if (raylib.isKeyPressed(.p)) {
            gravity = 0.0;
            desired_len = 1.0;
            repel_strength = 1.0;
            friction_strength = 1.0;
        }

        _ = raygui.slider(.{
            .x = 730,
            .width = 220,
            .y = 10,
            .height = 20,
        }, "gravity", "", &gravity, 0.0, 20.0);
        _ = raygui.slider(.{
            .x = 730,
            .width = 220,
            .y = 40,
            .height = 20,
        }, "desired length", "", &desired_len, 0.0, 10.0);
        _ = raygui.slider(.{
            .x = 730,
            .width = 220,
            .y = 70,
            .height = 20,
        }, "repel force", "", &repel_strength, 0.0, 10.0);
        _ = raygui.slider(.{
            .x = 730,
            .width = 220,
            .y = 100,
            .height = 20,
        }, "friction", "", &friction_strength, 1.0, 10.0);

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
            n.physicsStep(nodes.items, dt, desired_len, friction_strength);
        }

        { // drawing related
            // figure out needed dimensions
            var min_x: f32 = 0.0;
            var max_x: f32 = 0.0;
            var min_y: f32 = 0.0;
            var max_y: f32 = 0.0;
            var max_depth: usize = 0;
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
                if (node.depth > max_depth) max_depth = node.depth;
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
            const range = max_x - min_x;

            var to_add: ?Node = null;

            raylib.beginDrawing();
            raylib.clearBackground(.black);

            for (nodes.items[1..]) |node| {
                const parent = nodes.items[node.parent_id.?];
                raylib.drawLine(
                    10 + @as(i32, @intFromFloat(700.0 * (node.pos[0] - min_x) / range)),
                    10 + @as(i32, @intFromFloat(700.0 * (node.pos[1] - min_y) / range)),
                    10 + @as(i32, @intFromFloat(700.0 * (parent.pos[0] - min_x) / range)),
                    10 + @as(i32, @intFromFloat(700.0 * (parent.pos[1] - min_y) / range)),
                    .white,
                );
            }
            const node_size = 87.5 / range;
            for (nodes.items, 0..) |*node, i| {
                const node_pos: raylib.Vector2 = .{
                    .x = 10.0 + 700.0 * (node.pos[0] - min_x) / range,
                    .y = 10.0 + 700.0 * (node.pos[1] - min_y) / range,
                };
                raylib.drawCircle(
                    @intFromFloat(node_pos.x),
                    @intFromFloat(node_pos.y),
                    node_size,
                    .fromHSV(
                        @floatFromInt((node.depth * 360 / (max_depth + 1)) % 360),
                        1.0,
                        1.0,
                    ),
                );

                if (raylib.isMouseButtonPressed(.left)) {
                    const mouse_pos = raylib.getMousePosition();
                    const diff = mouse_pos.subtract(node_pos);
                    if (diff.lengthSqr() < node_size * node_size) {
                        to_add = .{
                            .parent_id = i,
                            .depth = node.depth + 1,
                            .pos = .{
                                node.pos[0] + rand.float(f32) * 2.0 - 1.0,
                                node.pos[1] + rand.float(f32) * 2.0 - 1.0,
                            },
                        };
                    }
                }
            }

            raylib.drawFPS(730, 130);
            raylib.endDrawing();

            if (to_add) |node| {
                try nodes.append(gpa, node);
            }
        }
    }
}
