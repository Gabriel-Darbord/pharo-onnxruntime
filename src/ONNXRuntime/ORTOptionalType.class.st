"
I am the type of a tensor or a sequence that may be absent. In Pharo, nil is the absent one. A present one is a value of the type that I hold, and nothing in it says that it was optional.

Example:

	type := session inputs first valueType.
	type description.           ""'optional(tensor(float))'""
	type itemType description.  ""'tensor(float)'""

Instance variables:
- itemType: the ORTValueType of a value that is present
"
Class {
	#name : 'ORTOptionalType',
	#superclass : 'ORTValueType',
	#instVars : [
		'itemType'
	],
	#category : 'ONNXRuntime-Types',
	#package : 'ONNXRuntime',
	#tag : 'Types'
}

{ #category : 'instance creation' }
ORTOptionalType class >> of: aValueType [

	^ self new
		  itemType: aValueType;
		  yourself
]

{ #category : 'checking' }
ORTOptionalType >> check: anORTValue [
	"A present value has the type that I hold. The library does not look at the elements of an optional tensor as well as at the ones of another."

	anORTValue isAbsent ifTrue: [ ^ self ].
	itemType checkType: anORTValue valueType.
	itemType check: anORTValue
]

{ #category : 'checking' }
ORTOptionalType >> checkType: aValueType [

	itemType checkType: aValueType
]

{ #category : 'accessing' }
ORTOptionalType >> description [

	^ 'optional({1})' format: { itemType description }
]

{ #category : 'testing' }
ORTOptionalType >> isOptional [

	^ true
]

{ #category : 'testing' }
ORTOptionalType >> isSupported [

	^ itemType isSupported
]

{ #category : 'accessing' }
ORTOptionalType >> itemType [
	"The type of a value that is present."

	^ itemType
]

{ #category : 'initialization' }
ORTOptionalType >> itemType: aValueType [

	itemType := aValueType
]

{ #category : 'converting' }
ORTOptionalType >> readFrom: anAddress of: aRuntime [
	"The native value is present: ORTValue looks at that first."

	^ itemType readFrom: anAddress of: aRuntime
]

{ #category : 'converting' }
ORTOptionalType >> valueFrom: anObject in: aRuntime [

	^ anObject ifNil: [ ORTAbsentValue of: self ] ifNotNil: [ itemType valueFrom: anObject in: aRuntime ]
]

{ #category : 'converting' }
ORTOptionalType >> valueOnAddress: anAddress of: aRuntime [

	^ itemType valueOnAddress: anAddress of: aRuntime
]
