[1mdiff --git a/src/amd/vulkan/radv_image.c b/src/amd/vulkan/radv_image.c[m
[1mindex 7b1206c6e7c..779cf1527cd 100644[m
[1m--- a/src/amd/vulkan/radv_image.c[m
[1m+++ b/src/amd/vulkan/radv_image.c[m
[36m@@ -578,6 +578,8 @@[m [mradv_patch_image_from_extra_info(struct radv_device *device, struct radv_image *[m
          image->planes[plane].surface.flags |= RADEON_SURF_SCANOUT;[m
          if (instance->debug_flags & RADV_DEBUG_NO_DISPLAY_DCC)[m
             image->planes[plane].surface.flags |= RADEON_SURF_DISABLE_DCC;[m
[32m+[m[32m      } else if (create_info->bo_metadata) {[m
[32m+[m[32m         image->planes[plane].surface.flags &= ~RADEON_SURF_SCANOUT;[m
       }[m
 [m
       if (create_info->prime_blit_src && !pdev->info.sdma_supports_compression) {[m
[36m@@ -1289,18 +1291,26 @@[m [mradv_image_create_layout(struct radv_device *device, struct radv_image_create_in[m
 [m
             surf->tile_swizzle = md->kmw.tile_swizzle;[m
 [m
[31m-            if (md->kmw.pitch_bytes && pdev->info.gfx_level >= GFX9) {[m
[32m+[m[32m            if (md->kmw.pitch_bytes) {[m
                unsigned pitch = md->kmw.pitch_bytes / surf->bpe;[m
 [m
[31m-               if (pitch != surf->u.gfx9.surf_pitch) {[m
[31m-                  unsigned slices = surf->surf_size / surf->u.gfx9.surf_slice_size;[m
[31m-[m
[31m-                  surf->u.gfx9.uses_custom_pitch = true;[m
[31m-                  surf->u.gfx9.surf_pitch = pitch;[m
[31m-                  surf->u.gfx9.epitch = pitch - 1;[m
[31m-                  surf->u.gfx9.pitch[0] = pitch;[m
[31m-                  surf->u.gfx9.surf_slice_size = (uint64_t)pitch * surf->u.gfx9.surf_height * surf->bpe;[m
[31m-                  surf->total_size = surf->surf_size = surf->u.gfx9.surf_slice_size * slices;[m
[32m+[m[32m               if (pdev->info.gfx_level >= GFX9) {[m
[32m+[m[32m                  if (pitch != surf->u.gfx9.surf_pitch) {[m
[32m+[m[32m                     unsigned slices = surf->surf_size / surf->u.gfx9.surf_slice_size;[m
[32m+[m
[32m+[m[32m                     surf->u.gfx9.uses_custom_pitch = true;[m
[32m+[m[32m                     surf->u.gfx9.surf_pitch = pitch;[m
[32m+[m[32m                     surf->u.gfx9.epitch = pitch - 1;[m
[32m+[m[32m                     surf->u.gfx9.pitch[0] = pitch;[m
[32m+[m[32m                     surf->u.gfx9.surf_slice_size = (uint64_t)pitch * surf->u.gfx9.surf_height * surf->bpe;[m
[32m+[m[32m                     surf->total_size = surf->surf_size = surf->u.gfx9.surf_slice_size * slices;[m
[32m+[m[32m                  }[m
[32m+[m[32m               } else if (pitch != surf->u.legacy.level[0].nblk_x && image->vk.mip_levels == 1 &&[m
[32m+[m[32m                          image->vk.array_layers == 1) {[m
[32m+[m[32m                  surf->u.legacy.level[0].nblk_x = pitch;[m
[32m+[m[32m                  surf->u.legacy.level[0].slice_size_dw =[m
[32m+[m[32m                     ((uint64_t)pitch * surf->u.legacy.level[0].nblk_y * surf->bpe) / 4;[m
[32m+[m[32m                  surf->total_size = surf->surf_size = (uint64_t)surf->u.legacy.level[0].slice_size_dw * 4;[m
                }[m
             }[m
 [m
[1mdiff --git a/src/amd/vulkan/winsys/wddm2/radv_wddm2_bo.c b/src/amd/vulkan/winsys/wddm2/radv_wddm2_bo.c[m
[1mindex 6586126378f..27f486c26e0 100644[m
[1m--- a/src/amd/vulkan/winsys/wddm2/radv_wddm2_bo.c[m
[1m+++ b/src/amd/vulkan/winsys/wddm2/radv_wddm2_bo.c[m
[36m@@ -34,6 +34,7 @@[m
 #include "radv_wddm2_bo.h"[m
 #include "radv_wddm2_cs.h"[m
 #include "util/u_memory.h"[m
[32m+[m[32m#include "amd/common/sid.h"[m
 [m
 /* Xlib headers conflict with DXGI headers */[m
 #ifdef Status[m
[36m@@ -129,16 +130,21 @@[m [mstruct alloc_surf {[m
    uint32_t format;[m
    uint32_t width;[m
    uint32_t height;[m
[31m-   uint32_t width_in_texels;[m
[31m-   uint32_t height_in_texels;[m
[32m+[m[32m   uint32_t pitch_bytes;[m
[32m+[m[32m   uint32_t aligned_height;[m
    uint32_t depth;[m
    uint32_t slice_size;[m
[31m-   uint32_t _unknown0[16];[m
[32m+[m[32m   uint32_t _unknown0[4];[m
[32m+[m[32m   uint32_t tile_swizzle;[m
[32m+[m[32m   uint32_t _unknown1[4];[m
[32m+[m[32m   uint32_t legacy_tile_info;[m
[32m+[m[32m   uint32_t legacy_tile_index;[m
[32m+[m[32m   uint32_t _unknown2[5];[m
    uint32_t width2;[m
    uint32_t height2;[m
    uint32_t depth2;[m
    uint32_t size;[m
[31m-   uint32_t _unknown1[41];[m
[32m+[m[32m   uint32_t _unknown3[41];[m
 };[m
 [m
 struct alloc_metadata  {[m
[36m@@ -290,8 +296,8 @@[m [mfill_alloc_pdata(struct radv_wddm2_winsys *ws, uint64_t size, unsigned alignment[m
       surf->resource_type = 1; // 1D[m
       surf->width = size;[m
       surf->height = 1;[m
[31m-      surf->width_in_texels = size;[m
[31m-      surf->height_in_texels = 1;[m
[32m+[m[32m      surf->pitch_bytes = size;[m
[32m+[m[32m      surf->aligned_height = 1;[m
       surf->depth = 1;[m
       surf->slice_size = size;[m
       surf->width2 = size;[m
[36m@@ -703,10 +709,45 @@[m [mradv_wddm2_bo_from_handle(struct radeon_winsys *_ws, void *handle, unsigned prio[m
    bo->base.obj_id = bo->base.handle = alloc_info[0].hAllocation;[m
    bo->base.size = entry->bo_info.phys_size;[m
 [m
[31m-   bo->md.u.gfx9.swizzle_mode = surf->swizzle_mode;[m
    bo->md.metadata_type = RADEON_METADATA_TYPE_KMW;[m
[31m-   bo->md.kmw.pitch_bytes = surf->width;[m
[31m-   bo->md.kmw.surf_size = surf->slice_size;[m
[32m+[m[32m   if ((entry->enabled_sections & ALLOC_SECTION_SURF) == ALLOC_SECTION_SURF) {[m
[32m+[m[32m      bo->md.kmw.pitch_bytes = surf->pitch_bytes;[m
[32m+[m[32m      bo->md.kmw.surf_size = surf->slice_size;[m
[32m+[m
[32m+[m[32m      if (ws->gpu_info.gfx_level < GFX9) {[m
[32m+[m[32m         uint32_t tile_idx = surf->legacy_tile_index & 0xff;[m
[32m+[m[32m         bool valid_tile_idx = (surf->legacy_tile_index & 0x80000000) &&[m
[32m+[m[32m                               tile_idx < ARRAY_SIZE(ws->gpu_info.si_tile_mode_array);[m
[32m+[m[32m         uint32_t array_mode = valid_tile_idx ?[m
[32m+[m[32m                               G_009910_ARRAY_MODE(ws->gpu_info.si_tile_mode_array[tile_idx]) : 0;[m
[32m+[m
[32m+[m[32m         if (array_mode >= V_009910_ARRAY_2D_TILED_THIN1) {[m
[32m+[m[32m            bo->md.u.legacy.macrotile = RADEON_LAYOUT_TILED;[m
[32m+[m[32m            bo->md.u.legacy.microtile = RADEON_LAYOUT_TILED;[m
[32m+[m[32m         } else if (array_mode >= V_009910_ARRAY_1D_TILED_THIN1) {[m
[32m+[m[32m            bo->md.u.legacy.macrotile = RADEON_LAYOUT_LINEAR;[m
[32m+[m[32m            bo->md.u.legacy.microtile = RADEON_LAYOUT_TILED;[m
[32m+[m[32m         } else {[m
[32m+[m[32m            bo->md.u.legacy.macrotile = RADEON_LAYOUT_LINEAR;[m
[32m+[m[32m            bo->md.u.legacy.microtile = RADEON_LAYOUT_LINEAR;[m
[32m+[m[32m         }[m
[32m+[m
[32m+[m[32m         uint32_t info = surf->legacy_tile_info;[m
[32m+[m[32m         uint32_t micro_tile_mode = (info >> 16) & 0x7;[m
[32m+[m[32m         bo->md.u.legacy.scanout = (array_mode >= V_009910_ARRAY_1D_TILED_THIN1) &&[m
[32m+[m[32m                                   (micro_tile_mode == V_009910_ADDR_SURF_DISPLAY_MICRO_TILING);[m
[32m+[m[32m         bo->md.u.legacy.num_banks = 2 << (info & 0x7);[m
[32m+[m[32m         bo->md.u.legacy.bankw = 1 << ((info >> 3) & 0x7);[m
[32m+[m[32m         bo->md.u.legacy.bankh = 1 << ((info >> 6) & 0x7);[m
[32m+[m[32m         bo->md.u.legacy.mtilea = 1 << ((info >> 9) & 0x7);[m
[32m+[m[32m         bo->md.u.legacy.tile_split = 64 << ((info >> 12) & 0xf);[m
[32m+[m[32m         bo->md.u.legacy.pipe_config = (info >> 19) & 0x1f;[m
[32m+[m[32m         bo->md.u.legacy.stride = surf->pitch_bytes;[m
[32m+[m[32m         bo->md.kmw.tile_swizzle = surf->tile_swizzle;[m
[32m+[m[32m      } else {[m
[32m+[m[32m         bo->md.u.gfx9.swizzle_mode = surf->swizzle_mode;[m
[32m+[m[32m      }[m
[32m+[m[32m   }[m
 [m
    /* Map the opened allocation into GPU virtual address space */[m
    D3DDDI_MAPGPUVIRTUALADDRESS map = {[m
[1mdiff --git a/src/vulkan/wsi/wsi_common_win32.cpp b/src/vulkan/wsi/wsi_common_win32.cpp[m
[1mindex 974a1581dab..6fa3e0d6901 100644[m
[1m--- a/src/vulkan/wsi/wsi_common_win32.cpp[m
[1m+++ b/src/vulkan/wsi/wsi_common_win32.cpp[m
[36m@@ -792,7 +792,7 @@[m [mwsi_dxgi_image_needs_blit(const struct wsi_device *wsi,[m
                           VkDevice device)[m
 {[m
    if ((wsi->win32.requires_blits && wsi->win32.requires_blits(device)) || params->storage_image)[m
[31m-      return wsi->win32.create_image_memory ? WSI_SWAPCHAIN_IMAGE_BLIT : WSI_SWAPCHAIN_BUFFER_BLIT;[m
[32m+[m[32m      return WSI_SWAPCHAIN_IMAGE_BLIT;[m
    return WSI_SWAPCHAIN_NO_BLIT;[m
 }[m
 [m
