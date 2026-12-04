-- CPU-only decoding; graphics uploads stay in the main thread.
require("love.image")
require("love.filesystem")
local req,res=...
while true do
  local job=req:demand()
  if job.quit then return end
  local ok,data=pcall(function()
    local source=job.path
    if job.abs then
      local f=assert(io.open(job.abs,"rb"))
      local bytes=f:read("*a");f:close()
      source=love.filesystem.newFileData(bytes,"cover")
    end
    local image=love.image.newImageData(source)
    local w,h=image:getDimensions()
    if math.max(w,h)>job.limit then
      local scale=job.limit/math.max(w,h)
      local nw,nh=math.max(1,math.floor(w*scale)),math.max(1,math.floor(h*scale))
      local small=love.image.newImageData(nw,nh)
      for y=0,nh-1 do
        local sy=math.min(h-1,math.floor((y+.5)*h/nh))
        for x=0,nw-1 do
          local sx=math.min(w-1,math.floor((x+.5)*w/nw))
          small:setPixel(x,y,image:getPixel(sx,sy))
        end
      end
      image:release();image=small
    end
    return image
  end)
  res:push(ok and {image=data} or {error=tostring(data)})
end
