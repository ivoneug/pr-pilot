// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Foundation

struct GitHubReleaseDTO: Decodable {

    struct Asset: Decodable {
        let name: String
        let state: String
        let size: Int64
        let digest: String?
        let downloadURL: URL

        private enum CodingKeys: String, CodingKey {
            case name
            case state
            case size
            case digest
            case downloadURL = "browser_download_url"
        }
    }

    let tag: String
    let draft: Bool
    let prerelease: Bool
    let assets: [Asset]

    private enum CodingKeys: String, CodingKey {
        case tag = "tag_name"
        case draft
        case prerelease
        case assets
    }

}
