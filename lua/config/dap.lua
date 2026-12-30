vim.pack.add {
		"https://github.com/rcarriga/nvim-dap-ui",
        "https://github.com/nvim-neotest/nvim-nio",
        "https://github.com/theHamsta/nvim-dap-virtual-text",
		"https://github.com/mfussenegger/nvim-dap",
}
local dap = require("dap")
local dapui = require("dapui")

local eigen_summaries = {}
for size = 2, 4 do
    local components = {}
    for i = 0, size - 1 do
        components[#components + 1] = ("${var.m_storage.m_data.array[%d]}"):format(i)
    end
    eigen_summaries[#eigen_summaries + 1] =
        ('type summary add -x "^Eigen::Matrix<[^,]+, *%d, *1 *(,|>)" --summary-string "(%s)"')
        :format(size, table.concat(components, ", "))
end

dapui.setup()
dap.listeners.after.event_initialized["dapui_config"] = function() dapui.open() end
dap.listeners.after.event_terminated["dapui_config"] = function() dapui.close() end
dap.listeners.after.event_exited["dapui_config"] = function() dapui.close() end
dap.configurations.cpp = {
    {
        type = "cpp";
        request = "launch";
        name = "Launch file";
        program = "build/debug";
        initCommands = eigen_summaries;
    },
    {
        type = "cpp";
        request = "launch";
        name = "Launch unittest";
        program = "build_release/unittest";
        initCommands = eigen_summaries;
    }
}
dap.adapters.cpp = {
    type = 'executable',
    command = 'codelldb', -- adjust as needed, must be absolute path
    name = "lldb"
}

local function find_debug_binary()
    local result = vim.system({
        "find", "build", "-maxdepth", "1", "-type", "f", "-perm", "/111", "-print0"
    }, { text = false }):wait()

    if result.code ~= 0 then
        vim.notify("Could not search the build directory for an executable", vim.log.levels.ERROR)
        return nil
    end

    local candidates = {}
    for path in result.stdout:gmatch("[^%z]+") do
        local header = vim.system({
            "readelf", "--file-header", path
        }, { text = true }):wait()
        local is_static_executable = header.code == 0
            and header.stdout:match("Type:%s+EXEC") ~= nil

        local segments = vim.system({
            "readelf", "--program-headers", path
        }, { text = true }):wait()
        local is_dynamic_executable = segments.code == 0
            and segments.stdout:match("INTERP") ~= nil

        if is_static_executable or is_dynamic_executable then
            local sections = vim.system({
                "readelf", "--sections", path
            }, { text = true }):wait()
            if sections.code == 0 and sections.stdout:match("%.debug_info") then
                table.insert(candidates, path)
            end
        end
    end

    table.sort(candidates, function(left, right)
        local left_is_test = left:match("test") ~= nil
        local right_is_test = right:match("test") ~= nil
        if left_is_test ~= right_is_test then
            return not left_is_test
        end
        return left < right
    end)

    if #candidates == 0 then
        vim.notify("No executable with debug information found directly in build/", vim.log.levels.ERROR)
        return nil
    end

    return candidates[1]
end

dap.configurations.python = {
    {
        type = 'python';
        request = 'launch';
        name = "Launch file";
        program = "${file}";
        console = "integratedTerminal";
    },
    {
        type = 'python';
        request = 'launch';
        name = "Debug PYTEST";
        module = 'pytest';
        args = { "-v", "${file}" };
        console = "integratedTerminal";
    };
    {
        type = 'python';
        request = 'launch';
        name = "Debug PYTEST (verbose)";
        module = 'pytest';
        args = { "-v", "-s", "${file}" };
        console = "integratedTerminal";
    }
}
dap.adapters.python = {
    type = 'executable';
    command = 'python';
    args = { '-m', 'debugpy.adapter' };
}

vim.keymap.set("n", "<F12>", function() require'dap'.toggle_breakpoint() end)
vim.keymap.set("n", "<F2>", function()
    require'dap'.continue()
    require'dapui'.open()
    vim.opt.cursorline = true
end)
vim.keymap.set("n", "<F5>", function() require'dap'.step_over() end)
vim.keymap.set("n", "<F6>", function() require'dap'.step_into() end)
vim.keymap.set("n", "<F9>", function()
    local ft = vim.bo.filetype
    if ft == "python" then
        dap.run({
            type = "python";
            request = "launch";
            name = "Launch file";
            program = "${file}";
            console = "integratedTerminal";
        })
    else
        local program = find_debug_binary()
        if not program then
            return
        end
        dap.run({
            type = "cpp";
            request = "launch";
            name = "Launch file";
            program = program;
            initCommands = eigen_summaries;
        })
    end
    dapui.open()
    vim.opt.cursorline = true
end)
vim.keymap.set("n", "<F10>", function()
    dap.run({
        type = "cpp";
        request = "launch";
        name = "Launch unittest";
        program = "build/unittest";
        initCommands = eigen_summaries;
    })
    dapui.open()
    vim.opt.cursorline = true
end)
vim.keymap.set("n", "<F3>", function()
    require'dap'.close()
    require'dapui'.close()
    vim.opt.cursorline = false
end)
