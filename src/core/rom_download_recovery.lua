-- Recover only ROM transfers with missing completion and exact server length.
-- Length alone does not prove integrity. Archives require full integrity
-- verification; raw ROMs require a catalog SHA-256. Explicit errors never pass.
local M={}
function M.valid_sha256(value)
  return type(value)=="string" and #value==64 and value:match("^%x+$")~=nil
end
function M.eligible(rc,received,expected)
  return rc==nil and type(expected)=="number" and expected>0 and received==expected
end
-- Segmented files are sparse: only the final promoted OUTFILE is eligible.
-- fetch.sh moves payload to OUTFILE exclusively after aria2 exits successfully
-- and its control file is gone. Never infer completeness from progress alone.
function M.complete(received,expected,accelerated,promoted_size)
  if accelerated then return M.eligible(nil,promoted_size,expected) end
  return M.eligible(nil,received,expected)
end
function M.accept_format(fmt,sha)
  return fmt=="zip" or fmt=="7z" or fmt=="rar" or M.valid_sha256(sha)
end
return M
