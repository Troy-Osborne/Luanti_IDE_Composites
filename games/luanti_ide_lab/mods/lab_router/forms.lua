-- Small reusable formspec builder; text arguments are always escaped.
local M={}
function M.new(escape,width,height)
    local parts={"formspec_version[4]size["..width..","..height.."]"}
    local function add(s) parts[#parts+1]=s end
    local function pos(x,y) return x..","..y end
    local a={}
    function a.label(x,y,text) add("label["..pos(x,y)..";"..escape(text).."]");return a end
    function a.field(x,y,w,h,key,label,value) add("field["..pos(x,y)..";"..pos(w,h)..";"..key..";"..escape(label)..";"..escape(value).."]");return a end
    function a.area(x,y,w,h,key,label,value) add("textarea["..pos(x,y)..";"..pos(w,h)..";"..key..";"..escape(label)..";"..escape(value).."]");return a end
    function a.button(x,y,w,h,key,label,exit) add((exit and "button_exit[" or "button[")..pos(x,y)..";"..pos(w,h)..";"..key..";"..escape(label).."]");return a end
    function a.dropdown(x,y,w,h,key,choices,selected)
        local list,index={},1
        for i,v in ipairs(choices) do list[i]=escape(v);if v==selected then index=i end end
        add("dropdown["..pos(x,y)..";"..pos(w,h)..";"..key..";"..table.concat(list,",")..";"..index.."]");return a
    end
    function a.tip(key,text) add("tooltip["..key..";"..escape(text).."]");return a end
    function a.build() return table.concat(parts) end
    return a
end
return M
