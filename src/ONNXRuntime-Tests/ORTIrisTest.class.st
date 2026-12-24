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

{ #category : 'private' }
ORTIrisTest >> assert: results sameNamesAndProbabilitiesAs: python [
	"The keys must be the same ones, not only equal numbers: an integer label is an integer."

	| maps |
	self assert: (results at: 'output_label') equals: (python at: 'label').
	maps := results at: 'output_probability'.
	self assert: maps size equals: (python at: 'probabilities') size.
	maps with: (python at: 'probabilities') do: [ :map :pairs |
			self assert: map size equals: pairs size.
			pairs do: [ :pair |
					| key |
					key := map keys detect: [ :each | each = pair first ] ifNone: [ self fail: pair first printString , ' is absent' ].
					self assert: key isInteger equals: pair first isInteger.
					self assert: ((map at: key) - pair last) abs <= 1.0e-6 ] ]
]

{ #category : 'private' }
ORTIrisTest >> flowers [

	^ (STONJSON fromString: (self needRepositoryFile: 'examples/iris/predictions.json') contents) at: 'flowers'
]

{ #category : 'tests' }
ORTIrisTest >> testExample [

	self needLibrary.
	self assert: (ORTIris classify: #( #( 5.1 3.5 1.4 0.2 ) #( 6.7 3.0 5.2 2.3 ) )) equals: #( 'setosa' 'virginica' )
]

{ #category : 'tests' }
ORTIrisTest >> testGuessFollowsTheLastFlower [
	"Whatever came between, the last thing that is told is the species of the last flower, and it is told once."

	| told done guess |
	self needLibrary.
	told := OrderedCollection new.
	done := Semaphore new.
	guess := ORTIrisGuess do: [ :species |
			         told add: species.
			         species = 'virginica' ifTrue: [ done signal ] ].
	[
		20 timesRepeat: [ guess flower: #( 5.1 3.5 1.4 0.2 ) ].
		self assert: ((guess flower: #( 6.7 3.0 5.2 2.3 )) wait at: 'label') equals: #( 'virginica' ).
		done wait.
		10 milliSeconds wait.
		self assert: told last equals: 'virginica'.
		self assert: (told occurrencesOf: 'virginica') equals: 1 ] ensure: [ guess close ]
]

{ #category : 'tests' }
ORTIrisTest >> testModelIsTheFileOfTheRepository [

	{
		('examples/iris/iris.onnx' -> ORTIris model).
		('examples/iris/zipmap/strings.onnx' -> ORTIris modelWithZipMap) } do: [ :each |
			| file |
			file := self needRepositoryFile: each key.
			self assert: each value equals: (file binaryReadStreamDo: [ :stream | stream upToEnd ]) ]
]

{ #category : 'tests' }
ORTIrisTest >> testNoFlowerHasNoProbabilities [

	self needLibrary.
	ORTSession onBytes: ORTIris modelWithZipMap do: [ :session |
			ORTTensor
				fromArray: #(  )
				shape: #( 0 4 )
				type: #float
				do: [ :input |
						| results |
						results := session run: { ('flowers' -> input) }.
						[ self assertEmpty: (results at: 'output_probability') asPharoValue ] ensure: [ results do: [ :each | each close ] ] ] ]
]

{ #category : 'tests' }
ORTIrisTest >> testProbabilitiesByName [

	| maps |
	self needLibrary.
	maps := ORTIris probabilitiesOf: #( #( 5.1 3.5 1.4 0.2 ) #( 6.7 3.0 5.2 2.3 ) ).
	self assert: (maps collect: [ :each | each keyAtValue: each values max ]) equals: #( 'setosa' 'virginica' ).
	maps do: [ :each | self assertCollection: each keys hasSameElements: #( 'setosa' 'versicolor' 'virginica' ) ]
]

{ #category : 'tests' }
ORTIrisTest >> testSameNamesAndProbabilitiesAsPython [

	| flowers |
	self needLibrary.
	flowers := self flowers.
	self assert: flowers size equals: 50.
	self zipMapSessionsDo: [ :session :python |
		self assert: (session evaluate: { ('flowers' -> flowers) }) sameNamesAndProbabilitiesAs: (python at: 'together') ]
]

{ #category : 'tests' }
ORTIrisTest >> testSameNamesAndProbabilitiesAsPythonOneByOne [

	| flowers |
	self needLibrary.
	flowers := self flowers.
	self zipMapSessionsDo: [ :session :python |
			self assert: (python at: 'alone') size equals: flowers size.
			flowers
				with: (python at: 'alone')
				do: [ :flower :answer | self assert: (session evaluate: { ('flowers' -> { flower }) }) sameNamesAndProbabilitiesAs: answer ] ]
]

{ #category : 'tests' }
ORTIrisTest >> testSameNamesAndProbabilitiesAsPythonWithNativeValues [

	| flowers |
	self needLibrary.
	flowers := self flowers.
	self zipMapSessionsDo: [ :session :python |
			ORTTensor from: flowers type: #float do: [ :input |
					| results |
					results := session run: { ('flowers' -> input) }.
					[ self assert: (results collect: [ :each | each asPharoValue ]) sameNamesAndProbabilitiesAs: (python at: 'together') ]
						ensure: [ results do: [ :each | each close ] ] ] ]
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

{ #category : 'private' }
ORTIrisTest >> zipMapSessionsDo: aBlock [
	"Evaluate the block with a session on each model that was converted with ZipMap, and what Python answers with it."

	| predictions |
	predictions := STONJSON fromString: (self needRepositoryFile: 'examples/iris/zipmap/predictions.json') contents.
	self assertCollection: predictions keys hasSameElements: #( 'strings' 'integers' 'large_integers' 'unicode' ).
	predictions keysAndValuesDo: [ :name :answers |
			ORTSession
				onFile: (self needRepositoryFile: ('examples/iris/zipmap/{1}.onnx' format: { name }))
				do: [ :session | aBlock value: session value: answers ] ]
]
