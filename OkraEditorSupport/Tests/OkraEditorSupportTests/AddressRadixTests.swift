//
//  AddressRadixTests.swift
//  OkraEditorSupportTests
//
//  Created by Yoshimasa Niwa on 7/26/26.
//

import Foundation
import Testing
@testable
import OkraEditorSupport

@Test
func `writes an address in the radix it is read in`() {
    #expect(AddressRadix.hexadecimal.text(of: 0x1A2B) == "0x1A2B")
    #expect(AddressRadix.decimal.text(of: 0x1A2B) == "6699")
    #expect(AddressRadix.hexadecimal.text(of: 0) == "0x0")
}

@Test
func `reads an address with or without its prefix`() {
    #expect(AddressRadix.hexadecimal.byteOffset(of: "1a2b") == 0x1A2B)
    #expect(AddressRadix.hexadecimal.byteOffset(of: "0x1A2B") == 0x1A2B)
    #expect(AddressRadix.hexadecimal.byteOffset(of: "  0X10  ") == 0x10)
    #expect(AddressRadix.decimal.byteOffset(of: "6699") == 6699)
}

@Test
func `reads no address from what is not one`() {
    #expect(AddressRadix.hexadecimal.byteOffset(of: "") == nil)
    #expect(AddressRadix.hexadecimal.byteOffset(of: "0x") == nil)
    #expect(AddressRadix.hexadecimal.byteOffset(of: "zz") == nil)
    #expect(AddressRadix.hexadecimal.byteOffset(of: "-10") == nil)
    // The decimal field does not quietly read hexadecimal digits.
    #expect(AddressRadix.decimal.byteOffset(of: "1A") == nil)
    #expect(AddressRadix.decimal.byteOffset(of: "0x10") == nil)
}
