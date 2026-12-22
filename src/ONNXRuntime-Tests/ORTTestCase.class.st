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

{ #category : 'testing' }
ORTTestCase >> isOnContinuousIntegration [

	^ OSEnvironment current includesKey: 'CI'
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

{ #category : 'running' }
ORTTestCase >> skipFor: aReason [

	self isOnContinuousIntegration ifTrue: [ self fail: aReason ].
	self skip: aReason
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
