-- Vulkan-Headers: include/vulkan and include/vk_video as its CMake project installs them, copied (nothing is built).
function build(slice, options, deps)
    local p = slice.prefix
    otok.copy(slice.source .. "/include/vulkan", p .. "/include/vulkan")
    otok.copy(slice.source .. "/include/vk_video", p .. "/include/vk_video")
    return { libraries = {}, headers = p .. "/include" }
end
