"
I am the superclass of the tests that need something from outside the image: the ONNX Runtime library, a C compiler, the operator cases.

When it is absent, the test is skipped with a reason. On a continuous integration server, which sets the environment variable CI, it fails instead: there a test that does not run must be seen.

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
	"Answer the runtime, or skip the test when no library is found."

	^ [ ORTRuntime current ]
		  on: ORTLibraryNotFoundError
		  do: [ :error | self skipFor: error messageText ]
]

{ #category : 'running' }
ORTTestCase >> skipFor: aReason [

	self isOnContinuousIntegration ifTrue: [ self fail: aReason ].
	self skip: aReason
]
