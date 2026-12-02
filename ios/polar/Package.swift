// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
  name: "polar",
  platforms: [
    .iOS("15.0")
  ],
  products: [
    .library(name: "polar", targets: ["polar"])
  ],
  dependencies: [
    .package(name: "FlutterFramework", path: "../FlutterFramework"),
    .package(url: "https://github.com/polarofficial/polar-ble-sdk.git", exact: "9.0.0"),
  ],
  targets: [
    .target(
      name: "polar",
      dependencies: [
        .product(name: "FlutterFramework", package: "FlutterFramework"),
        .product(name: "PolarBleSdk", package: "polar-ble-sdk"),
      ]
    )
  ]
)
