"
I read the first bytes of a native library, to know for which system and which processor it was built, without loading it. I know the three formats: ELF (Linux), Mach-O (macOS), also with several processors in one file, and PE (Windows). I also see when the end of the file was not written.

Example:

	(ORTBinaryFormat readFile: '/usr/lib/libonnxruntime.so' asFileReference) targets. ""#('Linux x64')""
	ORTBinaryFormat damageOf: '/usr/lib/libonnxruntime.so' asFileReference. ""nil""

Instance variables:
- header: the first bytes of the file
"
Class {
	#name : 'ORTBinaryFormat',
	#superclass : 'Object',
	#instVars : [
		'header'
	],
	#category : 'ONNXRuntime-Native',
	#package : 'ONNXRuntime',
	#tag : 'Native'
}

{ #category : 'accessing' }
ORTBinaryFormat class >> damageOf: aFileReference [
	"What shows that the end of the file was not written, or nil.
	On Linux the loader trusts the file, and the process dies when a part is missing. macOS refuses a file that is cut short, but ends the process when it uses a page whose hash, at the end of the file, was not written. Windows refuses a file that is cut short, except when only its signature is, and loads one whose end holds zeros."

	^ aFileReference binaryReadStreamDo: [ :stream | (self on: (stream next: 4096)) damageIn: stream size: aFileReference size ]
]

{ #category : 'accessing' }
ORTBinaryFormat class >> elfMark [
	"What a file of Linux begins with."

	^ #[ 16r7F 16r45 16r4C 16r46 ]
]

{ #category : 'accessing' }
ORTBinaryFormat class >> machOMark [
	"What a library of macOS begins with."

	^ #[ 16rCF 16rFA 16rED 16rFE ]
]

{ #category : 'instance creation' }
ORTBinaryFormat class >> on: aByteArray [

	^ self new
		  header: aByteArray;
		  yourself
]

{ #category : 'private' }
ORTBinaryFormat class >> processorNamed: aString [

	(#( 'arm64' 'aarch64' ) includes: aString asLowercase) ifTrue: [ ^ 'arm64' ].
	(#( 'x86_64' 'x64' 'amd64' 'x86-64' ) includes: aString asLowercase) ifTrue: [ ^ 'x64' ].
	^ aString
]

{ #category : 'instance creation' }
ORTBinaryFormat class >> readFile: aFileReference [

	^ self on: (aFileReference binaryReadStreamDo: [ :stream | stream next: 4096 ])
]

{ #category : 'accessing' }
ORTBinaryFormat class >> thisTarget [
	"The system and the processor of this VM, written as #targets writes them."

	| platform |
	platform := OSPlatform current.
	^ '{1} {2}' format: {
			  (platform isMacOS
				   ifTrue: [ 'macOS' ]
				   ifFalse: [
						   platform isWindows
							   ifTrue: [ 'Windows' ]
							   ifFalse: [ 'Linux' ] ]).
			  (self processorNamed: platform processorArchitecture) }
]

{ #category : 'accessing' }
ORTBinaryFormat class >> universalMark [
	"What a file of macOS for several processors begins with."

	^ #[ 16rCA 16rFE 16rBA 16rBE ]
]

{ #category : 'accessing' }
ORTBinaryFormat >> damageIn: aStream size: aSize [

	self isElf ifTrue: [ ^ self elfDamageIn: aStream size: aSize ].
	self isWindows ifTrue: [ ^ (ORTPortableExecutable on: aStream size: aSize) damage ].
	^ self machODamageIn: aStream size: aSize
]

{ #category : 'private' }
ORTBinaryFormat >> elfDamageIn: aStream size: aSize [

	| expected |
	expected := self expectedSizeIn: aStream size: aSize.
	aSize < expected ifTrue: [
			^ 'it is cut short, with {1} bytes of {2}' format: {
					  aSize.
					  expected } ].
	(self lacksSectionsIn: aStream) ifTrue: [ ^ self unwrittenEnd ].
	^ nil
]

{ #category : 'private' }
ORTBinaryFormat >> elfTargets [

	^ { ('Linux ' , (self processorOf: (self integerAt: 18 size: 2) in: {
			    (62 -> 'x64').
			    (183 -> 'arm64') })) }
]

{ #category : 'private' }
ORTBinaryFormat >> endOfSegments [
	"My bytes are a table of segments. Each entry says where the bytes of the segment begin in the file, and how many there are."

	^ (0 to: header size - 1 by: self segmentEntrySize)
		  inject: 0
		  into: [ :end :start | end max: (self integerAt: start + 8 size: 8) + (self integerAt: start + 32 size: 8) ]
]

{ #category : 'private' }
ORTBinaryFormat >> expectedSizeIn: aStream size: aSize [
	"How many bytes the file must have at least. An ELF header of 64 bits says where two tables are: the segments, which are the parts of the file that are loaded, and the sections, which are often at the end. The file must hold the tables and the segments."

	| start length end |
	header size < 64 ifTrue: [ ^ 64 ].
	start := self integerAt: 32 size: 8.
	length := (self integerAt: 56 size: 2) * self segmentEntrySize.
	end := start + length max: self sectionsStart + (self sectionCount * self sectionEntrySize).
	end > aSize ifTrue: [ ^ end ].
	aStream position: start.
	^ end max: (self class on: (aStream next: length)) endOfSegments
]

{ #category : 'initialization' }
ORTBinaryFormat >> header: aByteArray [

	header := aByteArray
]

{ #category : 'private' }
ORTBinaryFormat >> integerAt: anOffset size: aSize [
	"A little-endian number."

	^ (header copyFrom: anOffset + 1 to: anOffset + aSize) reversed asInteger
]

{ #category : 'testing' }
ORTBinaryFormat >> isElf [

	^ header beginsWith: self class elfMark
]

{ #category : 'testing' }
ORTBinaryFormat >> isWindows [

	^ header beginsWith: 'MZ' asByteArray
]

{ #category : 'private' }
ORTBinaryFormat >> lacksSectionsIn: aStream [
	"Some programs give a file its full size before they write it. When they are interrupted, zeros are left at the end, and the last section, which is never empty, is one of them."

	self sectionCount = 0 ifTrue: [ ^ false ].
	aStream position: self sectionsStart + (self sectionCount - 1 * self sectionEntrySize).
	^ (aStream next: self sectionEntrySize) allSatisfy: [ :each | each = 0 ]
]

{ #category : 'private' }
ORTBinaryFormat >> machODamageIn: aStream size: aSize [

	self machOStarts do: [ :each |
		(ORTMachOSignature on: aStream size: aSize start: each) lacksHashes ifTrue: [ ^ self unwrittenEnd ] ].
	^ nil
]

{ #category : 'private' }
ORTBinaryFormat >> machOStarts [
	"Where the libraries for macOS begin in the file: there is one for each processor."

	(header beginsWith: self class machOMark) ifTrue: [ ^ #( 0 ) ].
	(header beginsWith: self class universalMark) ifFalse: [ ^ #(  ) ].
	^ [ self universalEntries collect: [ :each | (header copyFrom: each + 8 to: each + 11) asInteger ] ]
		  on: SubscriptOutOfBounds
		  do: [ #(  ) ]
]

{ #category : 'private' }
ORTBinaryFormat >> machOTargetOf: aProcessorType [

	^ 'macOS ' , (self processorOf: aProcessorType in: {
			   (16r1000007 -> 'x64').
			   (16r100000C -> 'arm64') })
]

{ #category : 'private' }
ORTBinaryFormat >> processorOf: aNumber in: associations [

	^ associations asDictionary at: aNumber ifAbsent: [ 'processor {1}' format: { aNumber } ]
]

{ #category : 'private' }
ORTBinaryFormat >> sectionCount [

	^ self integerAt: 60 size: 2
]

{ #category : 'private' }
ORTBinaryFormat >> sectionEntrySize [

	^ self integerAt: 58 size: 2
]

{ #category : 'private' }
ORTBinaryFormat >> sectionsStart [

	^ self integerAt: 40 size: 8
]

{ #category : 'private' }
ORTBinaryFormat >> segmentEntrySize [
	"The bytes of an entry in the table of segments, in a file of 64 bits."

	^ 56
]

{ #category : 'accessing' }
ORTBinaryFormat >> targets [
	"What the library was built for, such as #('macOS arm64'). Empty when it is no library, or a damaged one."

	^ [
		  self isElf
			  ifTrue: [ self elfTargets ]
			  ifFalse: [
					  (header beginsWith: self class machOMark)
						  ifTrue: [ { (self machOTargetOf: (self integerAt: 4 size: 4)) } ]
						  ifFalse: [
								  (header beginsWith: self class universalMark)
									  ifTrue: [ self universalTargets ]
									  ifFalse: [ self windowsTargets ] ] ] ]
		  on: SubscriptOutOfBounds
		  do: [ #(  ) ]
]

{ #category : 'private' }
ORTBinaryFormat >> universalEntries [
	"A Mach-O file for several processors begins with their list, in big-endian order. I answer the index in my header of each entry: its processor, then 4 bytes later a variant, and then where its library begins."

	^ (1 to: (header copyFrom: 5 to: 8) asInteger) collect: [ :index | index - 1 * 20 + 9 ]
]

{ #category : 'private' }
ORTBinaryFormat >> universalTargets [

	^ self universalEntries collect: [ :each | self machOTargetOf: (header copyFrom: each to: each + 3) asInteger ]
]

{ #category : 'private' }
ORTBinaryFormat >> unwrittenEnd [

	^ 'its end was never written and holds zeros'
]

{ #category : 'private' }
ORTBinaryFormat >> windowsTargets [

	| start |
	(header beginsWith: 'MZ' asByteArray) ifFalse: [ ^ #(  ) ].
	start := self integerAt: 60 size: 4.
	^ { ('Windows ' , (self processorOf: (self integerAt: start + 4 size: 2) in: {
			    (16r8664 -> 'x64').
			    (16rAA64 -> 'arm64') })) }
]
