package.path="src/?.lua;"..package.path
local J=require("lib.json")
local input=[[{"long":"abcdefghijklmnopqrstuvwxyz 0123456789","empty":"","url":"https://example.org/a%20b.zip","escape":"a\"b\\c\/d\n\t\r\b\f","unicode":"\u00e9\uD83D\uDE00","list":[1,-2,3.5,6e2,true,false],"obj":{"a":"x"}}]]
local v,err=J.decode(input)
assert(v,err)
assert(v.long=="abcdefghijklmnopqrstuvwxyz 0123456789" and v.empty=="")
assert(v.url=="https://example.org/a%20b.zip")
assert(v.escape=="a\"b\\c/d\n\t\r\b\f")
assert(v.unicode=="\195\169\240\159\152\128")
assert(v.list[4]==600 and v.list[5]==true and v.list[6]==false)
assert(J.decode([["abc]])==nil)
assert(J.decode([["abc\q"]])==nil)
assert(J.decode([[{"a":"x"} garbage]])==nil)
local n=0
local w=assert(J.decode(input,function()n=n+1 end))
assert(n>0 and J.encode(v)==J.encode(w))
local parts={}
for i=1,15988 do
 parts[i]=string.format('{"id":"rom-%d","name":"Game %d (USA)","section":"games","system_id":"gb","category":"gb","download_url":"https://example.org/rom/%d.zip"}',i,i,i)
end
local start=os.clock()
local data=assert(J.decode('['..table.concat(parts,',')..']'))
assert(#data==15988 and data[15988].id=="rom-15988")
print(string.format("JSON 15988 ROMs: %.3f s (runner CPU, not console)",os.clock()-start))
local R=require("core.rom_region")
assert(R.metadata("Game (USA)")=="US")
assert(R.metadata("Game [Japan]")=="JP")
assert(R.metadata("Game (USA, Europe)")=="WW")
assert(R.metadata("Game") == nil)
assert(R.detect({download_url="https://example.org/Game%20%28Japan%29.zip"})=="JP")
print("PASS: JSON escapes, unicode, malformed input, 15988 records, checkpoints and region parity")

assert(J.decode(' { "a" : [ true , false , 12.5 , -2 ], "b" : {} } ').a[4]==-2)
for _,s in ipairs({'{"a":1,}','[1,]','{"a" 1}','{"a":trueX}','[false true]','{"a":nul}','{','['}) do
 assert(J.decode(s)==nil,"malformed accepted: "..s)
end
assert(R.url_metadata("https://example.org/Game%20%5bJapan%5d.zip")=="JP")
assert(R.url_metadata("https://example.org/Game%20%5BUSA%5D.zip")=="US")
assert(R.url_metadata("https://example.org/Game.zip?region=(Japan)")==nil)
assert(R.metadata("Game (USA, USA)") == nil)
assert(R.metadata("Game (USA, Europe, nonsense)") == nil)
assert(R.metadata("Game (USA, Europe, USA)") == "WW")
