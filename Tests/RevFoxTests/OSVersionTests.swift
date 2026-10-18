//
//  OSVersionTests.swift
//  RevFoxTests
//

import Testing

@testable import RevFox

@Suite("OS version attribute")
struct OSVersionTests {

    @Test("The build is added from the system's description")
    func addsBuild() {
        #expect(
            SystemDeviceAttributes.osVersion(
                "26.5.2",
                described: "Version 26.5.2 (Build 23F84)"
            ) == "26.5.2 (Build 23F84)"
        )
    }

    @Test("Without a build the version stays as it is")
    func keepsVersionWithoutBuild() {
        #expect(SystemDeviceAttributes.osVersion("18.1", described: "Version 18.1") == "18.1")
        #expect(SystemDeviceAttributes.osVersion("18.1", described: "Version 18.1 (Build )") == "18.1")
    }
}
