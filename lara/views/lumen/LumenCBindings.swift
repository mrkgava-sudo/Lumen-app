//
//  LumenCBindings.swift
//  Lumen — C-объявления, которые нужны приложению
//

import Foundation

// Адаптация шрифта (font_patcher.m, Cyanide AGPL-3.0) — экспортируется из CYStatusAPI.m.
@_silgen_name("cy_fontpatch_adapt_file")
func cy_fontpatch_adapt_file(_ targetPath: UnsafePointer<CChar>?,
                             _ sourcePath: UnsafePointer<CChar>?,
                             _ outPath: UnsafeMutablePointer<CChar>?,
                             _ outPathLen: Int,
                             _ noteOut: UnsafeMutablePointer<CChar>?,
                             _ noteLen: Int) -> Bool
