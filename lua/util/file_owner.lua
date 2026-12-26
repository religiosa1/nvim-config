-- User and group name lookup through libc, as there's no command for it common to Linux and macOS
local ffi = require("ffi")

-- Only the leading fields, their layout is the same on Linux and macOS.
-- Custom names, because redefining a struct already declared by some plugin is an error.
ffi.cdef([[
  struct file_owner_passwd { char *name; char *password; uint32_t uid; uint32_t gid; };
  struct file_owner_group { char *name; char *password; uint32_t gid; };
  struct file_owner_passwd *file_owner_getpwuid(uint32_t uid) __asm__("getpwuid");
  struct file_owner_passwd *file_owner_getpwnam(const char *name) __asm__("getpwnam");
  struct file_owner_group *file_owner_getgrgid(uint32_t gid) __asm__("getgrgid");
  struct file_owner_group *file_owner_getgrnam(const char *name) __asm__("getgrnam");
]])

local M = {}

---Name from a passwd or group record. Falls back to the numeric id if there's no such record,
---or if the name would be ambiguous in "user:group" text (directory services allow spaces).
local function record_name(record, id)
  local name = record ~= nil and ffi.string(record.name) or ""
  return (name == "" or name:find("[%s:]")) and tostring(id) or name
end

---@param uid integer
---@param gid integer
---@return string "user:group"
function M.format(uid, gid)
  local user = record_name(ffi.C.file_owner_getpwuid(uid), uid)
  local group = record_name(ffi.C.file_owner_getgrgid(gid), gid)
  return user .. ":" .. group
end

---@param owner string "user:group", either can be a numeric id
---@return integer? uid
---@return integer? gid
---@return string? error
function M.resolve(owner)
  local user, group = owner:match("^([^:]+):([^:]+)$")
  if not user then
    return nil, nil, ("Expected user:group, got '%s'"):format(owner)
  end
  local user_record = ffi.C.file_owner_getpwnam(user)
  local uid = user_record ~= nil and user_record.uid or tonumber(user:match("^%d+$"))
  if not uid then
    return nil, nil, ("No such user '%s'"):format(user)
  end
  local group_record = ffi.C.file_owner_getgrnam(group)
  local gid = group_record ~= nil and group_record.gid or tonumber(group:match("^%d+$"))
  if not gid then
    return nil, nil, ("No such group '%s'"):format(group)
  end
  return uid, gid
end

return M
