-- Byahe365 fee profile (D22): the "best" route is the SHORTEST ROAD DISTANCE,
-- so the delivery fee is always the cheapest one. Same road rules as OSRM's
-- car profile (motorcycles use the same public roads in the pilot area).
-- Lives next to car.lua in /opt so its lib/ requires resolve.
local car = require('car')

local base_setup = car.setup
car.setup = function()
  local profile = base_setup()
  profile.properties.weight_name = 'distance'
  return profile
end

return car
