"
I read the first bytes of a native library, to know for which system and which processor it was built, without loading it. I know the three formats: ELF (Linux), Mach-O (macOS), also with several processors in one file, and PE (Windows).

Example:

	(ORTBinaryFormat readFile: '/usr/lib/libonnxruntime.so' asFileReference) targets. ""#('Linux x64')""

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

{ #category : 'private' }
ORTBinaryFormat >> elfTargets [

	^ { ('Linux ' , (self processorOf: (self integerAt: 18 size: 2) in: {
			    (62 -> 'x64').
			    (183 -> 'arm64') })) }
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

{ #category : 'accessing' }
ORTBinaryFormat >> targets [
	"What the library was built for, such as #('macOS arm64'). Empty when it is no library, or a damaged one."

	^ [
		  (header beginsWith: #[ 16r7F 16r45 16r4C 16r46 ])
			  ifTrue: [ self elfTargets ]
			  ifFalse: [
					  (header beginsWith: #[ 16rCF 16rFA 16rED 16rFE ])
						  ifTrue: [ { (self machOTargetOf: (self integerAt: 4 size: 4)) } ]
						  ifFalse: [
								  (header beginsWith: #[ 16rCA 16rFE 16rBA 16rBE ])
									  ifTrue: [ self universalTargets ]
									  ifFalse: [ self windowsTargets ] ] ] ]
		  on: SubscriptOutOfBounds
		  do: [ #(  ) ]
]

{ #category : 'private' }
ORTBinaryFormat >> universalTargets [
	"A Mach-O file for several processors begins with their list, in big-endian order."

	| count |
	count := (header copyFrom: 5 to: 8) asInteger.
	^ (1 to: count) collect: [ :index |
			  | start |
			  start := index - 1 * 20 + 9.
			  self machOTargetOf: (header copyFrom: start to: start + 3) asInteger ]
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
