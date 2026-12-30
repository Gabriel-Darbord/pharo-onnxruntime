"
I am the superclass of the tests that need something from outside the image: the ONNX Runtime library, a C compiler, the operator cases, a checkout of the repository.

When it is absent, the test is skipped with a reason. On a continuous integration server, which sets the environment variable CI, it fails instead: there a test that does not run must be seen. With the environment variable ONNXRUNTIME_DOWNLOAD, the first test that needs the library downloads it.

Example:

	ORTLibrary path: '/path/to/libonnxruntime.so'.
	ORTTensorTest suite run
"
Class {
	#name : 'ORTTestCase',
	#superclass : 'TestCase',
	#category : 'ONNXRuntime-Tests-Support',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Support'
}

{ #category : 'testing' }
ORTTestCase class >> isAbstract [

	^ self == ORTTestCase
]

{ #category : 'private' }
ORTTestCase >> assertBalanced: aLedger [

	self assertEmpty: aLedger live.
	self assertEmpty: aLedger wrongReleases
]

{ #category : 'private' }
ORTTestCase >> collectGarbage [

	3 timesRepeat: [
			Smalltalk garbageCollect.
			20 milliSeconds wait ]
]

{ #category : 'private' }
ORTTestCase >> commandToEnter: aDirectory [
	"On Windows, the directory can be on another disk than the image. There, cd goes to another disk only when it is asked to, and says nothing otherwise."

	^ (OSPlatform current isWindows
		   ifTrue: [ 'cd /d "{1}"' ]
		   ifFalse: [ 'cd "{1}"' ]) format: { aDirectory fullName }
]

{ #category : 'testing' }
ORTTestCase >> isOnContinuousIntegration [

	^ OSEnvironment current includesKey: 'CI'
]

{ #category : 'running' }
ORTTestCase >> linesOf: aProgram arguments: arguments [
	"What a C program prints, compiled with the header of the release. The test is skipped when there is no C compiler. The first start of the one of Visual Studio can take longer than a test may."

	| headers compile directory source output |
	headers := self needHeaders.
	self timeLimit: 2 minutes.
	compile := self needCompiler.
	directory := FileLocator temp asFileReference / UUID new asString.
	directory createDirectory.
	^ [
		  source := directory / 'program.c'.
		  output := directory / 'output.txt'.
		  source writeStreamDo: [ :stream | stream nextPutAll: (aProgram withLineEndings: String lf) ].
		  self assert: (LibC runCommand: (compile value: headers value: directory)) equals: 0.
		  self
			  assert: (LibC runCommand: ('{1} && {2} {3} > output.txt' format: {
							    (self commandToEnter: directory).
							    (OSPlatform current isWindows
								     ifTrue: [ '.\program.exe' ]
								     ifFalse: [ './program' ]).
							    (' ' join: (arguments collect: [ :each | '"{1}"' format: { each } ])) }))
			  equals: 0.
		  output contents lines ] ensure: [ directory ensureDeleteAll ]
]

{ #category : 'running' }
ORTTestCase >> needCompiler [
	"A block that answers the command that compiles program.c, for the directory of the headers and the one of the program. The test is skipped when there is no C compiler."

	OSPlatform current isWindows ifTrue: [ ^ self needWindowsCompiler ].
	(LibC runCommand: 'cc --version > /dev/null 2>&1') = 0 ifFalse: [ self skipFor: 'There is no C compiler' ].
	^ [ :headers :directory |
		  '{1} && cc -I "{2}" -o program program.c -ldl' format: {
				  (self commandToEnter: directory).
				  headers fullName } ]
]

{ #category : 'running' }
ORTTestCase >> needHeaders [
	"The directory of the C headers, which the archives of the releases hold beside the directory of the library."

	| directory |
	directory := self needLibrary library file parent parent / 'include'.
	(directory / 'onnxruntime_c_api.h') exists ifFalse: [ self skipFor: 'There are no C headers in ' , directory fullName ].
	^ directory
]

{ #category : 'running' }
ORTTestCase >> needLibrary [
	"Answer the runtime, or skip the test when no library is found. The environment variable ONNXRUNTIME_DOWNLOAD asks to download it instead."

	^ [ ORTRuntime current ]
		  on: ORTLibraryNotFoundError
		  do: [ :error |
				  (OSEnvironment current includesKey: 'ONNXRUNTIME_DOWNLOAD') ifFalse: [ self skipFor: error messageText ].
				  self timeLimit: 10 minutes.
				  ORTDownloader new download.
				  error retry ]
]

{ #category : 'running' }
ORTTestCase >> needRepositoryFile: aPath [
	"Answer a file of my repository, or skip the test when no checkout is known: the one of the continuous integration server, or the one that Iceberg has."

	| directories |
	directories := OrderedCollection new.
	OSEnvironment current at: 'GITHUB_WORKSPACE' ifPresent: [ :path | directories add: path asFileReference ].
	IceRepository registry do: [ :each | each location ifNotNil: [ :location | directories add: location ] ].
	^ directories
		  detect: [ :each | (each / aPath) exists ]
		  ifFound: [ :directory | directory / aPath ]
		  ifNone: [ self skipFor: 'No checkout of the repository holds ' , aPath ]
]

{ #category : 'private' }
ORTTestCase >> needWindowsCompiler [
	"The compiler of Visual Studio works only after a script has set its environment. The installer of Visual Studio has a program that finds the script."

	| programs script |
	programs := OSEnvironment current at: 'ProgramFiles(x86)' ifAbsent: [ 'C:\Program Files (x86)' ].
	script := (LibC resultOfCommand: ('cd /d "{1}\\Microsoft Visual Studio\\Installer" 2>nul && {2}' format: {
				            programs.
				            '.\vswhere.exe -latest -products * -find VC\Auxiliary\Build\vcvars64.bat' })) lines.
	script ifEmpty: [ self skipFor: 'There is no C compiler of Visual Studio' ].
	^ [ :headers :directory |
		  '{1} && call "{2}" >nul && cl /nologo /I "{3}" program.c >compiler.txt' format: {
				  (self commandToEnter: directory).
				  script first.
				  headers fullName } ]
]

{ #category : 'running' }
ORTTestCase >> referenceDirectory [

	^ OSEnvironment current
		  at: 'ONNXRUNTIME_REFERENCES'
		  ifPresent: [ :dir | dir asFileReference ]
		  ifAbsent: [ self skipFor: 'Run scripts/sparse_reference.py and set ONNXRUNTIME_REFERENCES' ]
]

{ #category : 'running' }
ORTTestCase >> skipFor: aReason [

	self isOnContinuousIntegration ifTrue: [ self fail: aReason ].
	self skip: aReason
]

{ #category : 'private' }
ORTTestCase >> waitUntilRunning: aRun [

	[ aRun state = #queued ] whileTrue: [ 1 milliSecond wait ].
	self assert: aRun state equals: #running
]

{ #category : 'running' }
ORTTestCase >> withModelFile: aBlock [
	"Evaluate the block with a file that holds a small model, in a directory that is deleted afterwards."

	| directory |
	directory := FileLocator temp asFileReference / UUID new asString.
	directory createDirectory.
	^ [
		  | file |
		  file := directory / 'model.onnx'.
		  file binaryWriteStreamDo: [ :stream | stream nextPutAll: ORTTestModels arithmetic ].
		  aBlock value: file ] ensure: [ directory ensureDeleteAll ]
]
