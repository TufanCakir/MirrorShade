//
//  ReferenceImportMode.swift
//  Mirror Shade
//
//  Created by Tufan Cakir on 25.12.26.
//

import SwiftUI

nonisolated enum ReferenceImportMode: String, CaseIterable,
    Identifiable, Sendable
{

    case activeLayer
    case imageLayer
    case allFrames

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .activeLayer:
            "Insert into active layer"

        case .imageLayer:
            "Import as image layer"

        case .allFrames:
            "Import into all frames"
        }
    }

    var symbol: String {
        switch self {
        case .activeLayer:
            "square.stack.3d.up.fill"

        case .imageLayer:
            "photo.badge.plus"

        case .allFrames:
            "film.stack"
        }
    }
}
