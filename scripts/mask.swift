// Runs Apple's person finder on a photo, on the Mac, and saves the mask. Usage: swift mask.swift photo.jpg mask.png
import CoreImage
import Foundation
import Vision

let input = URL(fileURLWithPath: CommandLine.arguments[1]), output = URL(fileURLWithPath: CommandLine.arguments[2])
let request = VNGeneratePersonSegmentationRequest()
request.qualityLevel = .accurate
request.outputPixelFormat = kCVPixelFormatType_OneComponent8
try VNImageRequestHandler(url: input).perform([request])
guard let buffer = request.results?.first?.pixelBuffer else { fatalError("no mask") }
let mask = CIImage(cvPixelBuffer: buffer)
try CIContext().writePNGRepresentation(of: mask, to: output, format: .L8, colorSpace: CGColorSpaceCreateDeviceGray())
CVPixelBufferLockBaseAddress(buffer, .readOnly)
let bytes = CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to: UInt8.self)
let count = CVPixelBufferGetBytesPerRow(buffer) * CVPixelBufferGetHeight(buffer)
let white = (0..<count).reduce(0) { $0 + (bytes[$1] > 127 ? 1 : 0) }
print("mask \(mask.extent.size), white \(Double(white) / Double(count))")
