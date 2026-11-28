-- Packed strings register at startup; geometry decodes only for the active zone.
local Runtime = assert(GrindingForeverRouteRuntime, "RouteIndex must load first")
assert(Runtime.RegisterPackedZone(1430, "GF2:1:1:0:0|||"))
