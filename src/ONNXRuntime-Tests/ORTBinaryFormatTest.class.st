"
I check what is read in the first bytes of a native library, for each format.
"
Class {
	#name : 'ORTBinaryFormatTest',
	#superclass : 'TestCase',
	#category : 'ONNXRuntime-Tests-Native',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Native'
}

{ #category : 'examples' }
ORTBinaryFormatTest class >> elfHeaderFor: aProcessor [

	| header |
	header := ByteArray new: 64.
	header replaceFrom: 1 to: 4 with: #[ 16r7F 16r45 16r4C 16r46 ].
	header at: 19 put: aProcessor \\ 256.
	header at: 20 put: aProcessor // 256.
	^ header
]

{ #category : 'private' }
ORTBinaryFormatTest >> checksumOf: bytes [
	"As Windows documents it: a sum of 16-bit numbers where what does not fit comes back at the other end, and then the size. The checksum itself, at 216, counts as zeros."

	| sum |
	sum := 0.
	0 to: bytes size - 1 by: 2 do: [ :offset |
			(offset between: 216 and: 219) ifFalse: [
					sum := sum + (bytes at: offset + 1) + ((bytes at: offset + 2 ifAbsent: [ 0 ]) * 256).
					sum := (sum bitAnd: 16rFFFF) + (sum >> 16) ] ].
	^ sum + bytes size
]

{ #category : 'private' }
ORTBinaryFormatTest >> damageOf: bytes [

	| file |
	file := FileSystem memory workingDirectory / 'library'.
	file binaryWriteStreamDo: [ :stream | stream nextPutAll: bytes ].
	^ ORTBinaryFormat damageOf: file
]

{ #category : 'private' }
ORTBinaryFormatTest >> signedLibrary [
	"A library of macOS of 400 bytes. After the header, a command of 16 bytes that means nothing here, and the one that says that the signature is at 200. The signature has one part, a code directory at 20, with 2 hashes of 32 bytes that begin 116 bytes after its beginning."

	| bytes |
	bytes := ByteArray new: 400.
	bytes replaceFrom: 1 to: 4 with: ORTBinaryFormat machOMark.
	bytes
		uint32AtOffset: 16 put: 2;
		uint32AtOffset: 32 put: 1;
		uint32AtOffset: 36 put: 16;
		uint32AtOffset: 48 put: 29;
		uint32AtOffset: 52 put: 16;
		uint32AtOffset: 56 put: 200.
	bytes replaceFrom: 201 to: 204 with: #[ 16rFA 16rDE 16r0C 16rC0 ].
	bytes
		at: 212 put: 1;
		at: 220 put: 20;
		at: 240 put: 116;
		at: 252 put: 2;
		at: 257 put: 32.
	bytes from: 337 to: 400 put: 7.
	^ bytes
]

{ #category : 'private' }
ORTBinaryFormatTest >> targetsOf: bytes [

	^ (ORTBinaryFormat on: bytes) targets
]

{ #category : 'tests' }
ORTBinaryFormatTest >> testDamage [
	"A table of one segment after the header, a segment of 200 bytes at 100, and a table of two sections at 400."

	| bytes |
	bytes := (self class elfHeaderFor: 62) , (ByteArray new: 936).
	self assert: (self damageOf: bytes) isNil.
	bytes
		uint64AtOffset: 32 put: 64;
		uint16AtOffset: 56 put: 1;
		uint64AtOffset: 64 + 8 put: 100;
		uint64AtOffset: 64 + 32 put: 200.
	self assert: (self damageOf: bytes) isNil.
	self assert: (self damageOf: (bytes first: 300)) isNil.
	self assert: (self damageOf: (bytes first: 299)) equals: 'it is cut short, with 299 bytes of 300'.
	self assert: (self damageOf: (bytes first: 100)) equals: 'it is cut short, with 100 bytes of 120'.
	self assert: (self damageOf: (bytes first: 30)) equals: 'it is cut short, with 30 bytes of 64'.
	bytes
		uint64AtOffset: 40 put: 400;
		uint16AtOffset: 58 put: 64;
		uint16AtOffset: 60 put: 2.
	self assert: (self damageOf: (bytes first: 310)) equals: 'it is cut short, with 310 bytes of 528'.
	self assert: (self damageOf: bytes) equals: 'its end was never written and holds zeros'.
	bytes at: 400 + 64 + 5 put: 3.
	self assert: (self damageOf: bytes) isNil
]

{ #category : 'tests' }
ORTBinaryFormatTest >> testDamageOfALibraryOfWindows [

	| library |
	library := self windowsLibrary.
	self assert: (self damageOf: library) isNil.
	{
		(999 -> 1000).
		(600 -> 1000).
		(460 -> 472).
		(140 -> 152).
		(30 -> 64) } do: [ :each |
			self assert: (self damageOf: (library first: each key)) equals: ('it is cut short, with {1} bytes of {2}' format: {
						 each key.
						 each value }) ].
	library from: 701 to: 1000 put: 0.
	self assert: (self damageOf: library) equals: 'its end was never written and holds zeros'
]

{ #category : 'tests' }
ORTBinaryFormatTest >> testDamageOfALibraryOfWindowsWithAChecksum [

	#( 1000 1001 1003 ) do: [ :size |
			| library damage |
			library := (ByteArray new: size withAll: 16rFE)
				           replaceFrom: 1 to: 1000 with: self windowsLibrary;
				           yourself.
			library uint32AtOffset: 216 put: (self checksumOf: library).
			self assert: (self damageOf: library) isNil.
			damage := 'the sum of its bytes is not the one that its header gives'.
			self assert: (self damageOf: (library copyWith: 1)) equals: damage.
			{
				250.
				600.
				size } do: [ :index |
					| other |
					other := library copy.
					other at: index put: 7.
					self assert: (self damageOf: other) equals: damage ] ]
]

{ #category : 'tests' }
ORTBinaryFormatTest >> testDamageOfASignature [

	| library unwritten |
	library := self signedLibrary.
	self assert: (self damageOf: library) isNil.
	unwritten := 'its end was never written and holds zeros'.
	#( 32 64 100 ) do: [ :count |
		self assert: (self damageOf: (library allButLast: count) , (ByteArray new: count)) equals: unwritten ].
	self assert: (self damageOf: (self universalFileOf: library)) isNil.
	self assert: (self damageOf: ((self universalFileOf: library) allButLast: 32) , (ByteArray new: 32)) equals: unwritten
]

{ #category : 'tests' }
ORTBinaryFormatTest >> testDamageOfOtherFormats [
	"Nothing is said of a file that has no signature, or of one that is cut short: the systems refuse the second one themselves."

	self assert: (self damageOf: #[  ]) isNil.
	self assert: (self damageOf: #[ 16rCF 16rFA 16rED 16rFE 12 0 0 1 ]) isNil.
	self assert: (self damageOf: #[ 16rCF 16rFA 16rED 16rFE 12 0 0 1 ] , (ByteArray new: 500)) isNil.
	self assert: (self damageOf: (self signedLibrary first: 399)) isNil.
	self assert: (self damageOf: #[ 16rCA 16rFE 16rBA 16rBE 0 0 0 2 ]) isNil.
	self assert: (self damageOf: 'MZ' asByteArray , (ByteArray new: 500)) isNil
]

{ #category : 'tests' }
ORTBinaryFormatTest >> testElf [

	self assert: (self targetsOf: (self class elfHeaderFor: 62)) equals: #( 'Linux x64' ).
	self assert: (self targetsOf: (self class elfHeaderFor: 183)) equals: #( 'Linux arm64' ).
	self assert: (self targetsOf: (self class elfHeaderFor: 40)) equals: #( 'Linux processor 40' )
]

{ #category : 'tests' }
ORTBinaryFormatTest >> testMachO [

	self assert: (self targetsOf: #[ 16rCF 16rFA 16rED 16rFE 7 0 0 1 0 0 0 0 ]) equals: #( 'macOS x64' ).
	self assert: (self targetsOf: #[ 16rCF 16rFA 16rED 16rFE 12 0 0 1 0 0 0 0 ]) equals: #( 'macOS arm64' )
]

{ #category : 'tests' }
ORTBinaryFormatTest >> testMachOForSeveralProcessors [

	self
		assert:
		(self targetsOf: #[ 16rCA 16rFE 16rBA 16rBE 0 0 0 2 ] , #[ 1 0 0 7 ] , (ByteArray new: 16) , #[ 1 0 0 12 ] , (ByteArray new: 16))
		equals: #( 'macOS x64' 'macOS arm64' )
]

{ #category : 'tests' }
ORTBinaryFormatTest >> testOtherFiles [

	{
		#[  ].
		#[ 1 2 3 ].
		'MZ' asByteArray.
		'#!/bin/sh' asByteArray.
		#[ 16r7F 16r45 16r4C 16r46 ].
		#[ 16rCA 16rFE 16rBA 16rBE 0 0 0 2 ] } do: [ :bytes | self assertEmpty: (self targetsOf: bytes) ]
]

{ #category : 'tests' }
ORTBinaryFormatTest >> testTheLibrariesOfTheVMAreWhole [

	| files |
	files := Smalltalk vm fullPath asFileReference parent allFiles select: [ :each | each basename includesSubstring: 'Plugin' ].
	self denyEmpty: files.
	files do: [ :file | self assert: (ORTBinaryFormat damageOf: file) isNil ]
]

{ #category : 'tests' }
ORTBinaryFormatTest >> testTheVMRunsOnThisTarget [
	"What is asked of a library is what the program that runs this test is made of."

	self
		assertCollection: (ORTBinaryFormat readFile: Smalltalk vm fullPath asFileReference) targets
		includesAll: { ORTBinaryFormat thisTarget }
]

{ #category : 'tests' }
ORTBinaryFormatTest >> testWindows [

	| header |
	header := ByteArray new: 256.
	header replaceFrom: 1 to: 2 with: 'MZ' asByteArray.
	header at: 61 put: 128.
	header replaceFrom: 129 to: 132 with: #[ 16r50 16r45 0 0 ].
	header replaceFrom: 133 to: 134 with: #[ 16r64 16r86 ].
	self assert: (self targetsOf: header) equals: #( 'Windows x64' ).
	header replaceFrom: 133 to: 134 with: #[ 16r64 16rAA ].
	self assert: (self targetsOf: header) equals: #( 'Windows arm64' )
]

{ #category : 'private' }
ORTBinaryFormatTest >> universalFileOf: aLibrary [
	"A file for two processors, with the same library at 100 and at 500."

	| header |
	header := ByteArray new: 100.
	header replaceFrom: 1 to: 8 with: ORTBinaryFormat universalMark , #[ 0 0 0 2 ].
	header
		at: 20 put: 100;
		at: 39 put: 1;
		at: 40 put: 244.
	^ header , aLibrary , aLibrary
]

{ #category : 'private' }
ORTBinaryFormatTest >> windowsLibrary [
	"A library of Windows of 1000 bytes. The header is at 128, and what the format calls the optional header has 240 bytes. Then comes the table of two sections: one of 200 bytes at 500, and one that has no bytes in the file. The signature is at 700."

	| bytes |
	bytes := ByteArray new: 1000.
	bytes replaceFrom: 1 to: 2 with: 'MZ' asByteArray.
	bytes at: 61 put: 128.
	bytes replaceFrom: 129 to: 134 with: #[ 16r50 16r45 0 0 16r64 16r86 ].
	bytes
		uint16AtOffset: 134 put: 2;
		uint16AtOffset: 148 put: 240;
		uint32AtOffset: 152 + 144 put: 700;
		uint32AtOffset: 152 + 148 put: 300;
		uint32AtOffset: 392 + 16 put: 200;
		uint32AtOffset: 392 + 20 put: 500;
		uint32AtOffset: 432 + 8 put: 4096.
	bytes from: 501 to: 1000 put: 16rAB.
	^ bytes
]
