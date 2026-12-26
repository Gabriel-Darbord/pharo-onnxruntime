"
I am an optional value that is absent: what a run answers for it, so that each output has a value to close. I hold nothing, and closing me does nothing.

An absent value is no empty one: a sequence without a tensor and a tensor without an element are present.

Example:

	result := (session run: { 'pair' -> nil }) at: 'samePair'.
	result isAbsent.      ""true""
	result asPharoValue.  ""nil""

Instance variables:
- valueType: the ORTOptionalType that the model declares
"
Class {
	#name : 'ORTAbsentValue',
	#superclass : 'ORTValue',
	#instVars : [
		'valueType'
	],
	#category : 'ONNXRuntime-Values',
	#package : 'ONNXRuntime',
	#tag : 'Values'
}

{ #category : 'instance creation' }
ORTAbsentValue class >> of: aValueType [

	^ self new
		  valueType: aValueType;
		  yourself
]

{ #category : 'calling' }
ORTAbsentValue >> addressFor: aRuntime [
	"The C API has no address for me: an absent input is left out of the call."

	ORTInvalidValueError signal: 'An absent value cannot be a part of another one.'
]

{ #category : 'converting' }
ORTAbsentValue >> asPharoValue [

	^ nil
]

{ #category : 'closing' }
ORTAbsentValue >> close [
	"There is nothing to release."

	
]

{ #category : 'closing' }
ORTAbsentValue >> closeIfOpen [

	
]

{ #category : 'printing' }
ORTAbsentValue >> inputDescription [
	"Only an optional type describes an absent input. An untyped absence has no declaration of its own."

	^ (valueType isNotNil and: [ valueType isOptional ])
		  ifTrue: [ valueType description ]
		  ifFalse: [ 'an absent value' ]
]

{ #category : 'testing' }
ORTAbsentValue >> isAbsent [

	^ true
]

{ #category : 'closing' }
ORTAbsentValue >> isClosed [
	"I have no memory that could be gone."

	^ false
]

{ #category : 'private' }
ORTAbsentValue >> kind [

	^ 'absent value'
]

{ #category : 'printing' }
ORTAbsentValue >> printOn: aStream [

	super printOn: aStream.
	valueType ifNil: [ ^ self ].
	aStream
		nextPut: $(;
		nextPutAll: valueType description;
		nextPut: $)
]

{ #category : 'accessing' }
ORTAbsentValue >> valueType [

	^ valueType
]

{ #category : 'initialization' }
ORTAbsentValue >> valueType: aValueType [

	valueType := aValueType
]

{ #category : 'calling' }
ORTAbsentValue >> withAddress: aBlock [

	self addressFor: nil
]
