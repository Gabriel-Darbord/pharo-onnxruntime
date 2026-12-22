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
ORTLibraryTest >> testMissingPathOfTheEnvironmentVariable [

	ORTLibrary path: nil.
	OSEnvironment current at: ORTLibrary variableName put: '/no/such/library'.
	self should: [ ORTLibrary find ] raise: ORTLibraryNotFoundError withExceptionDo: [ :error |
			#( '/no/such/library' 'ONNXRUNTIME_LIBRARY' 'ORTDownloader new download' ) do: [ :part |
				self assert: (error messageText includesSubstring: part) ] ]
]

{ #category : 'tests' }
ORTLibraryTest >> testMissingPathSaysWhatToDo [

	ORTLibrary path: '/no/such/library'.
	self should: [ ORTLibrary find ] raise: ORTLibraryNotFoundError withExceptionDo: [ :error |
			#( '/no/such/library' 'ORTLibrary path:' 'ORTDownloader new download' ) do: [ :part |
				self assert: (error messageText includesSubstring: part) ] ]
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
