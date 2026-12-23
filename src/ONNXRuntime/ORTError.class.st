"
I am the superclass of every error of this binding. Handle me to handle them all.

Example:

	[ ORTSession onFile: 'no such file.onnx' ]
		on: ORTError
		do: [ :error | error messageText ]

When the error is about a part of a value, my message begins with its place: the input, then the position in a sequence or the key in a map.

	[ session evaluate: { 'maps' -> { { 'cat' -> 1 } asDictionary. { 'cat' -> 'two' } asDictionary } } ]
		on: ORTError
		do: [ :error | error location ]. ""'input maps[2][''cat'']'""

Instance variables:
- location: a string, or nil
"
Class {
	#name : 'ORTError',
	#superclass : 'Error',
	#instVars : [
		'location'
	],
	#category : 'ONNXRuntime-Errors',
	#package : 'ONNXRuntime',
	#tag : 'Errors'
}

{ #category : 'locating' }
ORTError class >> atInput: aString during: aBlock [
	"Evaluate the block, and say in its error that it was about this input."

	^ self atName: 'input {1}' of: aString during: aBlock
]

{ #category : 'locating' }
ORTError class >> atItem: anObject during: aBlock [
	"Evaluate the block, and say in its error that it was about this item: the position in a sequence, or the key in a map."

	^ aBlock
		  on: self
		  do: [ :error |
				  error locateIn: ('[{1}]' format: { (anObject printStringLimitedTo: 100) }).
				  error pass ]
]

{ #category : 'private' }
ORTError class >> atName: aPattern of: aString during: aBlock [

	^ aBlock
		  on: self
		  do: [ :error |
				  error locateIn: (aPattern format: { aString }).
				  error pass ]
]

{ #category : 'locating' }
ORTError class >> atOutput: aString during: aBlock [
	"Evaluate the block, and say in its error that it was about this output."

	^ self atName: 'output {1}' of: aString during: aBlock
]

{ #category : 'locating' }
ORTError >> locateIn: aString [
	"The error goes out through the values that hold the wrong one: each of them comes before the ones already there."

	location := aString , self location
]

{ #category : 'accessing' }
ORTError >> location [
	"Where the wrong value is, such as input maps[2]['cat']: the third part is a key, the second one a position. Empty when there is nothing to say."

	^ location ifNil: [ '' ]
]

{ #category : 'accessing' }
ORTError >> messageText [

	^ location ifNil: [ super messageText ] ifNotNil: [
			  '{1}: {2}' format: {
					  location.
					  super messageText } ]
]
