// astxml.zig
// Parses processor XML at COMPTIME, forges static lookup table.
// No allocator. No runtime XML parsing.
// Source: /my_stock/etc/extension/config_processor_com.android.settings.xml

const std = @import("std");

pub const ProcessorEntry = struct {
    model: []const u8,
    name_en: []const u8,
    name_cn: []const u8,
};

const xml = @embedFile("../data/processor/config_processor_com.android.settings.xml");

fn findAttr(line: []const u8, attr: []const u8) ?[]const u8 {
    const needle = attr ++ "=\"";
    const start = std.mem.indexOf(u8, line, needle) orelse return null;
    const val_start = start + needle.len;
    const end = std.mem.indexOfPos(u8, line, val_start, "\"") orelse return null;
    return line[val_start..end];
}

fn countProcessors(comptime text: []const u8) usize {
    @setEvalBranchQuota(100_000_000);
    var count: usize = 0;
    var i: usize = 0;
    while (std.mem.indexOfPos(u8, text, i, "<processor")) |pos| {
        count += 1;
        i = pos + 1;
    }
    return count;
}

fn parseTable(comptime text: []const u8) [countProcessors(text)]ProcessorEntry {
    @setEvalBranchQuota(100_000_000);
    var table: [countProcessors(text)]ProcessorEntry = undefined;
    var idx: usize = 0;
    var i: usize = 0;
    while (std.mem.indexOfPos(u8, text, i, "<processor")) |pos| {
        const tag_end = std.mem.indexOfPos(u8, text, pos, "/>") orelse break;
        const line = text[pos..tag_end];
        const model = findAttr(line, "model_name") orelse continue;
        const name_en = findAttr(line, "name_en") orelse "";
        const name_cn = findAttr(line, "name_cn") orelse "";
        table[idx] = .{ .model = model, .name_en = name_en, .name_cn = name_cn };
        idx += 1;
        i = tag_end + 2;
    }
    return table;
}

pub const PROCESSOR_TABLE = parseTable(xml);

pub fn getProcessorName(model: []const u8, comptime use_cn: bool) ?[]const u8 {
    for (PROCESSOR_TABLE) |entry| {
        if (std.mem.eql(u8, entry.model, model)) {
            if (use_cn) return entry.name_cn;
            return entry.name_en;
        }
    }
    return null;
}

pub fn getCpuInfoName(model: []const u8) []const u8 {
    if (getProcessorName(model, false)) |name| return name;
    return model;
}

comptime {
    if (PROCESSOR_TABLE.len == 0) @compileError("astxml: table empty");
    const sm8850 = getProcessorName("SM8850", false) orelse @compileError("astxml: SM8850 missing");
    if (!std.mem.eql(u8, sm8850, "Snapdragon® 8 Elite Gen 5 Mobile Platform")) {
        @compileError("astxml: SM8850 name mismatch");
    }
}
