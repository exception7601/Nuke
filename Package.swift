// swift-tools-version: 6.0

import PackageDescription

let package = Package(
  name: "Nuke",
  platforms: [.iOS(.v12)],
  products: [
    .library(
      name: "Nuke",
      targets: [
        "Nuke",
      ]
    ),
  ],

  targets: [
    .binaryTarget(
      name: "Nuke",
      url: "https://github.com/exception7601/Nuke/releases/download/14.0.1/nuke-5cc9c4bc99d57b54.zip",
      checksum: "f91245502de8b6c2826a935c3e49eed1e3e739ff737d86907d2f419ec7d60421"
    )
  ]
)
