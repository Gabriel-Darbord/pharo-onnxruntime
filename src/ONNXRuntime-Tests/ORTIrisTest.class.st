"
I check that the example model answers in Pharo what it answers in Python.
"
Class {
	#name : 'ORTIrisTest',
	#superclass : 'ORTTestCase',
	#category : 'ONNXRuntime-Tests-Examples',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Examples'
}

{ #category : 'tests' }
ORTIrisTest >> testExample [

	self needLibrary.
	self assert: (ORTIris classify: #( #( 5.1 3.5 1.4 0.2 ) #( 6.7 3.0 5.2 2.3 ) )) equals: #( 'setosa' 'virginica' )
]

{ #category : 'tests' }
ORTIrisTest >> testModelIsTheFileOfTheRepository [

	| file |
	file := self needRepositoryFile: 'examples/iris/iris.onnx'.
	self assert: ORTIris model equals: (file binaryReadStreamDo: [ :stream | stream upToEnd ])
]

{ #category : 'tests' }
ORTIrisTest >> testSamePredictionsAsPython [
	"The probabilities are 32-bit floats: the last digit may change from one processor to another."

	| predictions results |
	self needLibrary.
	predictions := STONJSON fromString: (self needRepositoryFile: 'examples/iris/predictions.json') contents.
	results := ORTSession
		           onFile: (self needRepositoryFile: 'examples/iris/iris.onnx')
		           do: [ :session | session evaluate: { ('flowers' -> (predictions at: 'flowers')) } ].
	self assert: (results at: 'label') equals: (predictions at: 'label').
	(results at: 'probabilities')
		with: (predictions at: 'probabilities')
		do: [ :mine :python | mine with: python do: [ :one :other | self assert: one closeTo: other precision: 1.0e-5 ] ]
]
