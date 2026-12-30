"
I check how the library is found, and what is said when it is absent, built for another system, or too old. The files are in a memory file system: nothing is loaded from them.

Instance variables:
- path: the path of the user before the test
- variable: the environment variable before the test
- directory: a directory in memory
"
Class {
	#name : 'ORTLibraryTest',
	#superclass : 'ORTTestCase',
	#instVars : [
		'path',
		'variable',
		'directory'
	],
	#category : 'ONNXRuntime-Tests-Native',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Native'
}

{ #category : 'private' }
ORTLibraryTest >> assertRefused: aFile [
	"The user chooses this file while a good library is loaded, which must not take its place."

	ORTLibrary path: aFile.
	self should: [ ORTRuntime current ] raise: ORTLibraryError withExceptionDo: [ :error |
			{
				aFile fullName.
				'cannot be loaded as ONNX Runtime'.
				'ORTDownloader new download' } do: [ :part | self assert: (error messageText includesSubstring: part) ] ].
	self should: [ (ORTLibrary on: aFile) version ] raise: ORTLibraryError
]

{ #category : 'private' }
ORTLibraryTest >> filePluginOfTheVM [

	^ Smalltalk vm fullPath asFileReference parent allFiles detect: [ :each | each basename includesSubstring: 'FilePlugin' ]
]

{ #category : 'private' }
ORTLibraryTest >> reasonToRefuse: aFile [

	^ ORTWindowsLoader new addressOf: 'OrtGetApiBase' in: aFile ifRefused: [ :reason | reason ]
]

{ #category : 'running' }
ORTLibraryTest >> setUp [

	super setUp.
	path := ORTLibrary path.
	variable := OSEnvironment current at: ORTLibrary variableName ifAbsent: [ nil ].
	directory := FileSystem memory workingDirectory
]

{ #category : 'running' }
ORTLibraryTest >> tearDown [

	ORTLibrary path: path.
	variable
		ifNil: [ OSEnvironment current removeKey: ORTLibrary variableName ]
		ifNotNil: [ OSEnvironment current at: ORTLibrary variableName put: variable ].
	super tearDown
]

{ #category : 'tests' }
ORTLibraryTest >> testAnotherLibraryLeavesTheOldRuntimeAlone [

	| runtime |
	runtime := self needLibrary.
	ORTLibrary path: runtime library file.
	self deny: ORTRuntime current identicalTo: runtime.
	self assert: runtime isValid.
	self assert: runtime version equals: ORTRuntime current version
]

{ #category : 'tests' }
ORTLibraryTest >> testAnotherLibraryLeavesTheOldSessionsAlone [
	"A session goes on with the library that opened it, which also makes the tensors that the user does not see."

	| file input |
	file := self needLibrary library file.
	input := { ('x' -> #( 1 2 )) }.
	ORTSession onBytes: ORTTestModels defaultInput do: [ :session |
			ORTTensor from: #( 1 2 ) type: #float do: [ :tensor |
					ORTLibrary path: file.
					self assert: ((session evaluate: input) at: 'y') equals: #( 12.0 24.0 ).
					(session run: { ('x' -> tensor) }) do: [ :each |
							self assert: each values equals: #( 12.0 24.0 ).
							each close ].
					ORTTensor from: #( 1 2 ) type: #float do: [ :new |
							self
								should: [ session run: { ('x' -> new) } ]
								raise: ORTInvalidValueError
								whoseDescriptionIncludes: 'another library'
								description: 'A tensor of the new library is refused' ].
					ORTSession
						onBytes: ORTTestModels defaultInput
						do: [ :new | self assert: ((new evaluate: input) at: 'y') equals: #( 12.0 24.0 ) ] ] ]
]

{ #category : 'tests' }
ORTLibraryTest >> testFileThatIsNoLibrary [

	| file |
	file := directory / 'library'.
	file writeStreamDo: [ :stream | stream nextPutAll: 'version https://git-lfs.github.com/spec/v1' ].
	self
		should: [ (ORTLibrary on: file) table ]
		raise: ORTWrongArchitectureError
		whoseDescriptionIncludes: 'no native library'
		description: 'It says that the file is no library'
]

{ #category : 'tests' }
ORTLibraryTest >> testLibraryCutShort [
	"What an interrupted copy leaves. On Linux, loading it would end the VM."

	| file |
	file := self needLibrary library file.
	{
		4096.
		100000.
		(file size // 2).
		(file size - 1) } do: [ :size |
		self withFileOf: (file binaryReadStreamDo: [ :stream | stream next: size ]) do: [ :copy | self assertRefused: copy ] ]
]

{ #category : 'tests' }
ORTLibraryTest >> testLibraryOfAnotherProcessor [

	| file |
	file := directory / 'library'.
	file binaryWriteStreamDo: [ :stream | stream nextPutAll: (ORTBinaryFormatTest elfHeaderFor: 243) ].
	self should: [ (ORTLibrary on: file) table ] raise: ORTWrongArchitectureError withExceptionDo: [ :error |
			{
				'Linux processor 243'.
				ORTBinaryFormat thisTarget.
				'ORTDownloader new download' } do: [ :part | self assert: (error messageText includesSubstring: part) ] ]
]

{ #category : 'tests' }
ORTLibraryTest >> testLibraryThatTheSystemRefuses [
	"The header names this system and this processor, and nothing follows. The loader of the system finds the error, on Linux too."

	| bytes kept |
	bytes := self needLibrary library file binaryReadStreamDo: [ :stream | stream next: 4096 ].
	kept := OSPlatform current isWindows
		        ifTrue: [ (bytes uint32AtOffset: 60) + 6 ]
		        ifFalse: [ 32 ].
	self withFileOf: (bytes first: kept) , (ByteArray new: 5000) do: [ :copy | self assertRefused: copy ]
]

{ #category : 'tests' }
ORTLibraryTest >> testLibraryTooOldForTheVersionAsked [

	| library |
	library := self needLibrary library.
	self should: [ (ORTLibrary on: library file apiVersion: 9999) table ] raise: ORTLibraryTooOldError withExceptionDo: [ :error |
			{
				library version.
				'9999'.
				'ORTDownloader new download' } do: [ :part | self assert: (error messageText includesSubstring: part) ] ]
]

{ #category : 'tests' }
ORTLibraryTest >> testLibraryWithZerosAfterItsHeader [
	"What is left when a program gave the copy its full size, and was interrupted. On Linux, loading it would end the VM."

	| file |
	file := self needLibrary library file.
	{
		4096.
		(file size // 2) } do: [ :size |
			self
				withFileOf: (file binaryReadStreamDo: [ :stream | stream next: size ]) , (ByteArray new: file size - size)
				do: [ :copy | self assertRefused: copy ] ]
]

{ #category : 'tests' }
ORTLibraryTest >> testLibraryWithZerosAtItsEnd [
	"The same when most of the file was written. On macOS, the hashes of the pages are at the end, and loading the library would end the VM. Windows would load it."

	| file |
	file := self needLibrary library file.
	#( 1000 60000 150000 250000 368000 400000 ) do: [ :count |
			| bytes |
			bytes := file binaryReadStreamDo: [ :stream | stream upToEnd ].
			bytes from: bytes size - count + 1 to: bytes size put: 0.
			self withFileOf: bytes do: [ :copy | self assertRefused: copy ] ]
]

{ #category : 'tests' }
ORTLibraryTest >> testLibraryWithoutTheFunction [
	"A library that loads, but is not ONNX Runtime: one of the VM."

	self needLibrary.
	self assertRefused: self filePluginOfTheVM
]

{ #category : 'tests' }
ORTLibraryTest >> testMissingPathOfTheEnvironmentVariable [

	ORTLibrary path: nil.
	OSEnvironment current at: ORTLibrary variableName put: '/no/such/library'.
	self should: [ ORTLibrary find ] raise: ORTLibraryNotFoundError withExceptionDo: [ :error |
			{
				'/no/such/library' asFileReference fullName.
				'ONNXRUNTIME_LIBRARY'.
				'ORTDownloader new download' } do: [ :part | self assert: (error messageText includesSubstring: part) ] ]
]

{ #category : 'tests' }
ORTLibraryTest >> testMissingPathSaysWhatToDo [

	ORTLibrary path: '/no/such/library'.
	self should: [ ORTLibrary find ] raise: ORTLibraryNotFoundError withExceptionDo: [ :error |
			{
				'/no/such/library' asFileReference fullName.
				'ORTLibrary path:'.
				'ORTDownloader new download' } do: [ :part | self assert: (error messageText includesSubstring: part) ] ]
]

{ #category : 'tests' }
ORTLibraryTest >> testNestedValuesOfAnotherLibrary [
	"A sequence and its values belong to one library."

	| file |
	file := self needLibrary library file.
	ORTSession onBytes: ORTTestModels sequences do: [ :session |
			ORTTensor from: #( 1 2 ) type: #float do: [ :old |
					ORTSequence withAll: { old } do: [ :sequence |
							ORTLibrary path: file.
							ORTTensor from: #( 1 2 ) type: #float do: [ :new |
									self
										should: [
												ORTSequence withAll: {
														old.
														new } ]
										raise: ORTInvalidValueError
										whoseDescriptionIncludes: '[2]: This tensor was made by another library'
										description: 'It says which one' ].
							ORTSequence from: #( 1 ) type: #float do: [ :new |
									self
										should: [ session run: { ('tensors' -> new) } ]
										raise: ORTInvalidValueError
										whoseDescriptionIncludes: 'input tensors: This sequence was made by another library'
										description: 'It says which one' ].
							"What the old library made goes on with it."
							self assert: ((session evaluate: { ('tensors' -> #( 1 2 )) }) at: 'length') equals: 2.
							(sequence at: 1) closeAfter: [ :tensor |
									ORTSequence
										withAll: {
												old.
												tensor }
										do: [ :both |
												(session run: { ('tensors' -> both) } outputs: #( 'same' )) do: [ :each |
														self assert: each asPharoValue equals: #( #( 1.0 2.0 ) #( 1.0 2.0 ) ).
														each close ] ] ] ] ] ]
]

{ #category : 'tests' }
ORTLibraryTest >> testPathMayBeADirectory [

	| file |
	file := directory / 'runtime' / 'lib' / ORTLibrary fileNames first.
	file ensureCreateFile.
	ORTLibrary path: directory / 'runtime'.
	self assert: ORTLibrary find file equals: file.
	ORTLibrary path: file parent.
	self assert: ORTLibrary find file equals: file
]

{ #category : 'tests' }
ORTLibraryTest >> testPathOfTheUserComesFirst [

	| file |
	OSEnvironment current at: ORTLibrary variableName put: '/not/this/one'.
	file := directory / 'my library'.
	file ensureCreateFile.
	ORTLibrary path: file.
	self assert: ORTLibrary find file equals: file
]

{ #category : 'tests' }
ORTLibraryTest >> testUsageEventsAreOff [

	self needLibrary.
	self assert: (OSEnvironment current at: 'ORT_DISABLE_TELEMETRY') equals: '1'
]

{ #category : 'tests' }
ORTLibraryTest >> testVersionOfALibraryThatIsGone [
	"The version is the one of what runs, not the one of its file."

	| file runtime |
	OSPlatform current isWindows ifTrue: [ ^ self skip: 'Windows does not let anybody delete a library that is loaded' ].
	file := self needLibrary library file.
	runtime := self
		           withFileOf: (file binaryReadStreamDo: [ :stream | stream upToEnd ])
		           do: [ :copy | ORTRuntime on: (ORTLibrary on: copy) ].
	self deny: runtime library file exists.
	self assert: runtime version equals: ORTRuntime current version
]

{ #category : 'tests' }
ORTLibraryTest >> testWindowsSaysWhyItRefuses [
	"The loader is given files that ORTLibrary refuses before. The first one needs no extension."

	OSPlatform current isWindows ifFalse: [ ^ self skip: 'Only Windows has this loader' ].
	self
		withFileOf: #[ 1 2 3 ]
		do: [ :file | self assert: (self reasonToRefuse: file) equals: 'Windows says that it is no valid library' ].
	self assert: ((self reasonToRefuse: '/no/such/library.dll' asFileReference) includesSubstring: 'Visual C++ Redistributable').
	self assert: (self reasonToRefuse: self filePluginOfTheVM) equals: 'it has no function OrtGetApiBase'
]

{ #category : 'private' }
ORTLibraryTest >> withFileOf: bytes do: aBlock [
	"The loader of the system needs a file on the disk."

	| file |
	file := FileLocator temp asFileReference / UUID new asString.
	^ [
		  file binaryWriteStreamDo: [ :stream | stream nextPutAll: bytes ].
		  aBlock value: file ] ensure: [ file ensureDelete ]
]
