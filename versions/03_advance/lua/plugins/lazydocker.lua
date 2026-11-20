return {
    "mgierada/lazydocker.nvim",
    dependencies = { "akinsho/toggleterm.nvim" },
    main = "lazydocker",
    opts = {},
    keys = {
        {
            "<leader>td",
            function()
                if vim.fn.executable("lazydocker") ~= 1 then
                    vim.notify("lazydocker 실행 파일을 찾지 못했습니다.", vim.log.levels.ERROR)
                    return
                end

                require("lazydocker").open()
            end,
            desc = "Open LazyDocker",
        },
    },
}
