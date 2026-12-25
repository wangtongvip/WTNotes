// 生成 macOS App 图标产物。
//
// 用法（在仓库根目录执行）：
//   swift tool/make_app_icon.swift
//
// 输入：tool/icon/icon_source.png（1024×1024，圆角主体 + 白底 + 柔和投影）
// 输出：macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_{16,32,64,128,256,512,1024}.png
//
// 版式遵循 macOS 图标规范：1024 画布内主体 824×824 居中（四周各留 100），
// 主体圆角半径 185，圆角与留白处全透明。

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let canvasSide = 1024
let bodySide = 824
let bodyRadius: CGFloat = 185
let outputSizes = [16, 32, 64, 128, 256, 512, 1024]

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let sourceURL = root.appendingPathComponent("tool/icon/icon_source.png")
let outputDirectory = root.appendingPathComponent(
  "macos/Runner/Assets.xcassets/AppIcon.appiconset"
)

guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else {
  fatalError("无法创建 sRGB 色彩空间")
}

func makeContext(side: Int) -> CGContext {
  guard
    let context = CGContext(
      data: nil,
      width: side,
      height: side,
      bitsPerComponent: 8,
      bytesPerRow: 0,
      space: colorSpace,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )
  else {
    fatalError("无法创建 \(side)×\(side) 位图上下文")
  }
  context.interpolationQuality = .high
  return context
}

// MARK: - 读取源图并定位主体

guard
  let imageSource = CGImageSourceCreateWithURL(sourceURL as CFURL, nil),
  let source = CGImageSourceCreateImageAtIndex(imageSource, 0, nil)
else {
  fatalError("无法读取源图：\(sourceURL.path)")
}

let sourceWidth = source.width
let sourceHeight = source.height
let bytesPerRow = sourceWidth * 4
var pixels = [UInt8](repeating: 0, count: sourceHeight * bytesPerRow)

pixels.withUnsafeMutableBytes { raw in
  guard
    let context = CGContext(
      data: raw.baseAddress,
      width: sourceWidth,
      height: sourceHeight,
      bitsPerComponent: 8,
      bytesPerRow: bytesPerRow,
      space: colorSpace,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )
  else {
    fatalError("无法创建源图位图上下文")
  }
  context.draw(source, in: CGRect(x: 0, y: 0, width: sourceWidth, height: sourceHeight))
}

// 主体是高饱和的靛蓝到紫渐变；白底与灰色投影都是中性色。
// 用饱和度（通道极差）判定主体，可以天然排除投影，只在抗锯齿边缘留一像素过渡。
func isBody(_ index: Int) -> Bool {
  let r = Int(pixels[index])
  let g = Int(pixels[index + 1])
  let b = Int(pixels[index + 2])
  let maxChannel = max(r, max(g, b))
  let minChannel = min(r, min(g, b))
  return maxChannel - minChannel >= 30 && maxChannel < 250
}

var minX = sourceWidth
var maxX = -1
var minY = sourceHeight
var maxY = -1

for y in 0..<sourceHeight {
  for x in 0..<sourceWidth {
    let index = y * bytesPerRow + x * 4
    guard isBody(index) else { continue }
    if x < minX { minX = x }
    if x > maxX { maxX = x }
    if y < minY { minY = y }
    if y > maxY { maxY = y }
  }
}

guard maxX > minX, maxY > minY else {
  fatalError("未能在源图中找到主体")
}

let bodyRect = CGRect(
  x: minX,
  y: minY,
  width: maxX - minX + 1,
  height: maxY - minY + 1
)
print("源图 \(sourceWidth)×\(sourceHeight)，主体包围盒 \(bodyRect)")

// 源图自带的大圆角与边缘抗锯齿会在合成后露出白边。
// 沿对角线量出圆角吃掉了多少像素，再向内收一圈裁出纯主体，
// 圆角形状完全交给下面的 185 圆角裁切决定。
var cornerInset = 0
let diagonalLimit = min(Int(bodyRect.width), Int(bodyRect.height))
while cornerInset < diagonalLimit {
  let index = (minY + cornerInset) * bytesPerRow + (minX + cornerInset) * 4
  if isBody(index) { break }
  cornerInset += 1
}
let inset = cornerInset + 6
let innerSide = diagonalLimit - inset * 2
guard innerSide > 0 else {
  fatalError("主体太小，无法裁出内部区域")
}

let innerRect = CGRect(
  x: minX + inset,
  y: minY + inset,
  width: innerSide,
  height: innerSide
)
print("圆角对角线占 \(cornerInset) 像素，向内收 \(inset)，内部区域 \(innerRect)")

guard let cropped = source.cropping(to: innerRect) else {
  fatalError("裁切主体失败")
}

// MARK: - 合成 1024 透明画布

let master = makeContext(side: canvasSide)
let targetRect = CGRect(
  x: CGFloat(canvasSide - bodySide) / 2,
  y: CGFloat(canvasSide - bodySide) / 2,
  width: CGFloat(bodySide),
  height: CGFloat(bodySide)
)

// 内部区域是正方形，直接铺满主体区域。
let drawRect = targetRect

master.addPath(
  CGPath(
    roundedRect: targetRect,
    cornerWidth: bodyRadius,
    cornerHeight: bodyRadius,
    transform: nil
  )
)
master.clip()
master.draw(cropped, in: drawRect)

guard let masterImage = master.makeImage() else {
  fatalError("合成主图失败")
}

// MARK: - 逐级减半缩放并写盘

func resized(_ image: CGImage, to side: Int) -> CGImage {
  var current = image
  while current.width > side {
    let next = max(side, current.width / 2)
    let context = makeContext(side: next)
    context.draw(current, in: CGRect(x: 0, y: 0, width: next, height: next))
    guard let stepped = context.makeImage() else {
      fatalError("缩放到 \(next) 失败")
    }
    current = stepped
  }
  return current
}

for side in outputSizes {
  let image = resized(masterImage, to: side)
  let outputURL = outputDirectory.appendingPathComponent("app_icon_\(side).png")
  guard
    let destination = CGImageDestinationCreateWithURL(
      outputURL as CFURL,
      UTType.png.identifier as CFString,
      1,
      nil
    )
  else {
    fatalError("无法创建输出文件：\(outputURL.path)")
  }
  CGImageDestinationAddImage(destination, image, nil)
  guard CGImageDestinationFinalize(destination) else {
    fatalError("写入失败：\(outputURL.path)")
  }
  print("已生成 app_icon_\(side).png")
}
