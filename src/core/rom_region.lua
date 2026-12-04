-- Region metadata only; never infer language from the title itself.
local R={}
R.alias={
 JP="JP",JAPAN="JP",JAPANESE="JP",J="JP",CN="CN",CH="CN",CHINA="CN",CHINESE="CN",TW="TW",TAIWAN="TW",HK="HK",["HONG KONG"]="HK",
 US="US",USA="US",["UNITED STATES"]="US",U="US",EU="EU",EUROPE="EU",E="EU",BR="BR",BRAZIL="BR",BRASIL="BR",
 KR="KR",KOREA="KR",K="KR",WORLD="WW",WW="WW",W="WW",ASIA="AS",AS="AS",AU="AU",AUSTRALIA="AU",CA="CA",CANADA="CA",
 UK="UK",["UNITED KINGDOM"]="UK",GB="UK",FR="FR",FRANCE="FR",DE="DE",GERMANY="DE",ES="ES",SPAIN="ES",
 IT="IT",ITALY="IT",PT="PT",PORTUGAL="PT",RU="RU",RUSSIA="RU",NL="NL",NETHERLANDS="NL",SE="SE",SWEDEN="SE",MX="MX",MEXICO="MX",
}
function R.token(s)
 if type(s)~="string" or s=="" then return nil end
 s=s:upper():match("^%s*(.-)%s*$")
 return R.alias[s]
end
local GROUP_PATTERNS={"%(([^()]*)%)","%[([^%[%]]*)%]"}
local function unescape(h) return string.char(tonumber(h,16)) end
function R.metadata(s)
 if type(s)~="string" or (not s:find("(",1,true) and not s:find("[",1,true)) then return nil end
 for _,pat in ipairs(GROUP_PATTERNS) do
  for group in s:gmatch(pat) do
   local code=R.token(group)
   if code then return code end
   if group:find(",",1,true) then
    local first,multi,valid=nil,false,true
    for part in group:gmatch("[^,]+") do
     local c=R.token(part)
     if not c then valid=false;break end
     if first and c~=first then multi=true else first=c end
    end
    if valid and multi then return "WW" end
   end
  end
 end
end
function R.url_metadata(url)
 if type(url)~="string" or url=="" then return nil end
 -- A region group must begin with a literal or percent-encoded bracket.
 if not url:find("(",1,true) and not url:find("[",1,true)
    and not url:find("%28",1,true) and not url:find("%5B",1,true)
    and not url:find("%5b",1,true) then return nil end
 local clean=url:match("^[^?#]*") or ""
 local file=clean:match("/([^/]+)$") or ""
 return R.metadata((file:gsub("%%(%x%x)",unescape)))
end
function R.detect(p)
 local explicit=R.token(p.region_tag) or R.token(p.region) or R.token(p.regiao)
 if explicit then return explicit end
 for _,s in ipairs({p.original_name or "",p.name or "",p.filename or ""}) do
  local c=R.metadata(s);if c then return c end
 end
 return R.url_metadata(p.download_url)
end
return R
