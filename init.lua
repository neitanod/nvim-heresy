local yaml = require('yaml')

local debug_file = "/tmp/heresy_debug/heresy_debug.txt"

local ensure_directory_exists = function(path)
  local dir = vim.fn.fnamemodify(path, ":h")
  if vim.fn.isdirectory(dir) == 0 then
    vim.fn.mkdir(dir, "p")
  end
end

local debug_print = function(msg)
  ensure_directory_exists(debug_file)
  local file = io.open(debug_file, "a")
  file:write(msg .. "\n")
  file:close()
end

debug_print("starting")

local function unescape(str)
  if not str then return str end
  return str:gsub("\\t", "\t")
             :gsub("\\n", "\n")
             :gsub("\\r", "\r")
             :gsub("\\\"", "\"")
             :gsub("\\\\", "\\")
end

local function load_config_file(filename)
  local path = vim.fn.expand(filename)
  local file = io.open(path, "r")
  if not file then
    -- print("Error: No se pudo abrir el archivo de configuración del menú.")
    return false
  end

  local content = file:read("*all")
  file:close()

  -- Parsear contenido JSON
  local menu_config

  local status, err = pcall(function()
    menu_config = yaml.eval(content)
  end)

  if not menu_config then
    print("Error: No se pudo parsear el archivo de configuración del menú.")
    print(file)
    return false
  end

  return menu_config
end

local function build_menu(menu_config)
  if menu_config and menu_config.menus then
    for _, menu in ipairs(menu_config.menus) do
      local items = {}
      for _, item in ipairs(menu.items) do
        table.insert(items, { unescape( item.label ), unescape( item.command ), unescape( item.tip )})
      end
      vim.fn['quickui#menu#install'](menu.name, items)
    end
  end
end

local function install_menus()
  -- Reset menus
  vim.fn['quickui#menu#reset']()
  -- Read menu file from project folder
  build_menu(load_config_file(get_project_folder() .. "/.heresy/heresymenu.yaml"))
  -- Read menu file from home folder
  build_menu(load_config_file("~/.heresymenu.yaml"))
end

-- Función para generar nombres de relleno
local function generate_random_name(prefix)
  return prefix .. tostring(math.random(100000, 999999))  -- Genera un número aleatorio entre 100000 y 999999
end

local toolbars = {}  -- Tabla para almacenar las toolbars por nombre

-- Nueva función: Crea las ventanas flotantes para las toolbars
local function create_floating_windows_for_toolbars()
  for name, toolbar in pairs(toolbars) do
    local column = toolbar.column
    local row = toolbar.row

    -- Verificar si la ventana ya existe y es válida
    if toolbar.win and vim.api.nvim_win_is_valid(toolbar.win) then
      vim.api.nvim_win_close(toolbar.win, true)  -- Cerrar la ventana existente
    end

    -- Manejo de coordenadas negativas (relativas a derecha/abajo)
    if column < 0 then
      -- Column negativo indica que la toolbar debe terminar en esa columna
      column = vim.o.columns + column - (toolbar.total_width - 1)
      -- column = vim.o.columns + column - toolbar.total_width  -- Ajustar la posición inicial para que termine en "column"
    end
    if row < 0 then
      row = vim.o.lines + row  -- Fila relativa a la parte inferior de la pantalla
    end

    -- Crear un buffer no listado y ventana flotante para la toolbar
    local buf = vim.api.nvim_create_buf(false, true)
    local opts = {
      style = "minimal",
      relative = "editor",
      width = toolbar.total_width,
      height = 1,
      row = row,
      col = column,
      focusable = false,
      border = nil,
    }

    -- Abrir la ventana y poner los íconos concatenados
    local win = vim.api.nvim_open_win(buf, false, opts)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { toolbar.concatenated_icons })

    -- Guardar el window ID en la estructura toolbar para futuras referencias
    toolbar.win = win
  end
end

local function build_toolbars(toolbar_config)
  if toolbar_config and toolbar_config.toolbars then
    for _, toolbar in ipairs(toolbar_config.toolbars) do
      local name = toolbar.name or generate_random_name("toolbar_")  -- Nombre de la toolbar o uno aleatorio
      local column = toolbar.column
      local row = toolbar.row

      -- Verificar si column y row son números, si no, convertirlos a números o asignar un valor por defecto
      if type(column) ~= "number" then
        column = tonumber(column) or -1  -- Si no se puede convertir, asumir el valor por defecto
      end
      if type(row) ~= "number" then
        row = tonumber(row) or 0  -- Si no se puede convertir, asumir el valor por defecto
      end

      local items = toolbar.items

      -- Si la toolbar ya existe, actualizar íconos, pero manejar coordenadas con cuidado
      if toolbars[name] then
        -- Sólo actualizar las coordenadas si se proporcionan en la redefinición
        if column ~= nil then
          toolbars[name].column = column
        end
        if row ~= nil then
          toolbars[name].row = row
        end

        -- Concatenar todos los íconos y manejar redefiniciones
        for _, item in ipairs(items) do
          local icon_name = item.name or generate_random_name("icon_")
          local icon = item.icon
          local command = item.command

          -- Si el ícono ya existe, actualizar sólo las propiedades proporcionadas
          if toolbars[name].icon_lookup and toolbars[name].icon_lookup[icon_name] then
            local existing_icon = toolbars[name].icon_lookup[icon_name]
            existing_icon.icon = icon or existing_icon.icon  -- Mantener el ícono si no se proporciona uno nuevo
            existing_icon.command = command or existing_icon.command  -- Mantener el comando si no se proporciona uno nuevo
          else
            -- Usar vim.fn.strdisplaywidth() para calcular el ancho visual del ícono
            local icon_display_width = vim.fn.strdisplaywidth(icon)
            --print(icon .. ": " .. vim.fn.strdisplaywidth(icon))

            -- Calcular el inicio y el final del ícono basado en su longitud visual
            local start_col = vim.fn.strdisplaywidth(toolbars[name].concatenated_icons) + 1
            toolbars[name].concatenated_icons = toolbars[name].concatenated_icons .. icon
            local new_icon = {
              name = icon_name,
              icon = icon,
              command = command,
              start_col = start_col,
              end_col = start_col + icon_display_width - 1
            }
            table.insert(toolbars[name].icons, new_icon)
            toolbars[name].icon_lookup[icon_name] = new_icon
          end
        end
        -- Actualizar el ancho total de la toolbar usando vim.fn.strdisplaywidth()
        toolbars[name].total_width = vim.fn.strdisplaywidth(toolbars[name].concatenated_icons)















      else
        -- Si la toolbar no existe, crearla
        local default_column = column or -1  -- Valor por defecto: columna a la derecha
        local default_row = row or 1         -- Valor por defecto: fila 1

        local concatenated_icons = ""
        local icon_info = {}

        -- Procesar los íconos
        for _, item in ipairs(items) do
          local icon_name = item.name or generate_random_name("icon_")
          local icon = item.icon
          local command = item.command

          local start_col = vim.fn.strdisplaywidth(concatenated_icons) + 1
          concatenated_icons = concatenated_icons .. icon
          local new_icon = {
            name = icon_name,
            icon = icon,
            command = command,
            start_col = start_col,
            end_col = vim.fn.strdisplaywidth(concatenated_icons)
          }
          table.insert(icon_info, new_icon)
        end

        -- Crear la nueva toolbar
        toolbars[name] = {
          column = default_column,
          row = default_row,
          icons = icon_info,
          total_width = vim.fn.strdisplaywidth(concatenated_icons),
          concatenated_icons = concatenated_icons,
          icon_lookup = {}
        }

        -- Crear la tabla de búsqueda por nombre de íconos
        for _, icon in ipairs(icon_info) do
          toolbars[name].icon_lookup[icon.name] = icon
        end
      end
    end
  end
end

_G.HeresyMenuOpen = function()
  vim.fn['quickui#menu#open']()
end

-- Función global para manejar el clic en un ícono
_G.HeresyHandleClickIcon = function()
  local mouse_pos = vim.fn.getmousepos()
  local clicked_row = mouse_pos.screenrow
  local clicked_col = mouse_pos.screencol

  -- Verificar cada toolbar para ver si el clic fue dentro de su ventana
  for _, toolbar in pairs(toolbars) do
    -- Calcular la posición de la toolbar
    local toolbar_row = toolbar.row
    local toolbar_col = toolbar.column

    -- Ajustar la verificación para columnas negativas
    if toolbar.column < 0 then
      toolbar_col = vim.o.columns + toolbar.column - (toolbar.total_width - 1)
    end

    -- Ajustar la verificación para filas negativas (row)
    if toolbar.row < 0 then
      toolbar_row = vim.o.lines + toolbar.row
    end

    -- Revisar si el clic está en la fila de la toolbar y dentro de la longitud de la toolbar
    if clicked_row == toolbar_row + 1 and clicked_col >= toolbar_col and clicked_col <= toolbar_col + toolbar.total_width then
      -- Determinar en qué ícono específico se hizo clic
      for _, icon in ipairs(toolbar.icons) do
        -- Ajustar la verificación para el ícono específico
        local icon_start = toolbar_col + icon.start_col
        local icon_end = toolbar_col + icon.end_col

        -- Verificar si el clic ocurrió dentro de este ícono
        if clicked_col >= icon_start and clicked_col <= icon_end then
          vim.cmd(icon.command)  -- Ejecutar el comando del ícono clickeado
          return true
        end
      end
    else
      vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes('<LeftMouse>', true, false, true),'n',false)

      -- Si el clic no fue en una toolbar, reenviar evento original de mouse
      -- vim.api.nvim_input('<LeftMouse>')
    end
  end
end

-- Mapear el clic una sola vez
-- vim.api.nvim_set_keymap('n', '<LeftMouse>', ':lua HeresyHandleClickIcon()<CR><LeftMouse>', { noremap = true, silent = true })
-- vim.api.nvim_set_keymap('n', '<LeftMouse>', ':lua HeresyHandleClickIcon()<CR>', { noremap = true, silent = true })

vim.keymap.set({'n', 'v', 's', 'i'}, '<LeftMouse>', function()
  local handled = HeresyHandleClickIcon()
  if not handled then
    vim.api.nvim_input('<LeftMouse>')
  end
end, { noremap = true, silent = true })

-- Autocmd para redibujar las toolbars al hacer resize de la terminal
vim.api.nvim_create_autocmd("VimResized", {
  callback = function()
    create_floating_windows_for_toolbars()  -- Redibujar las toolbars
  end,
})


local function install_icons()
  toolbars = {} -- reset toolbars
  -- Build from icons file from project folder
  build_toolbars(load_config_file(get_project_folder() .. "/.heresy/heresyicons.yaml"))
  -- Build from icons file from home folder
  build_toolbars(load_config_file("~/.heresyicons.yaml"))
  -- Show them
  create_floating_windows_for_toolbars()
end

-- Call the function to install the menus
install_menus()
-- Call the function to install the icons
install_icons()

function HeresyMenuOpen()
  vim.fn['quickui#menu#open']()
end
