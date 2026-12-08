# S02 preparation — isolated pure Lua prototype
This directory is not installed as a game mod and does not alter S01-002.
It explores the first reusable declarative interface contract: bounded, versioned readouts, integer inputs and action buttons. Stable resource/capability IDs are independent of transport. Each control must provide help; actions produce inert requests, not executable code. Only the trusted provider/dispatcher may resolve IDs, authorize effects, and atomically recheck state and descriptor revisions before writing. Labels are untrusted text and must be escaped by the future renderer. This is not an authorization layer or a rendered formspec.

The initial three control kinds are examples, not the eventual widget vocabulary. Extension kinds, schema/codec registration, native plugins, layout, assistance settings, binding/provider registry and dynamic rendering are deferred until S01 evidence is reviewed. Do not integrate this prototype prematurely. 

Run from repository root: `lua development/s02/test_descriptor.lua`. Tested with Lua 5.4 in a separate environment, not the Luanti engine or its LuaJIT build. Fourteen assertions passed. No runtime stage gate inferred.
