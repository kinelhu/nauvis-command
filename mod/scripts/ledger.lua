-- One balance a side (DESIGN.md, Economy): every source pays into it, every purchase reads it. Each source and each
-- purchase is counted too, for the debrief.
--   storage.ledger[force name] = {balance, earned = {[source] = credits}, spent = {[what] = credits}}
local ledger = {}

function ledger.init() storage.ledger = storage.ledger or {} end

local function book(force)
  local b = storage.ledger[force]
  if not b then b = {balance = 0, earned = {}, spent = {}}; storage.ledger[force] = b end
  return b
end

function ledger.balance(force) return book(force).balance end

function ledger.add(force, amount, source)
  local b = book(force)
  b.balance = b.balance + amount
  b.earned[source] = (b.earned[source] or 0) + amount
end

-- Spends if the balance holds it; false, and nothing spent, if not.
function ledger.spend(force, amount, what)
  local b = book(force)
  if b.balance < amount then return false end
  b.balance = b.balance - amount
  b.spent[what] = (b.spent[what] or 0) + amount
  return true
end

function ledger.set(force, amount) book(force).balance = amount end
function ledger.book(force) return book(force) end

return ledger
