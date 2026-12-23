"
I am the type of a sequence: values of one type, in an order. In Pharo it is an array. Each tensor of a sequence has a shape of its own.

Example:

	type := ORTSequenceType of: (ORTTensorType named: #float).
	type description.  ""'seq(tensor(float))'""
	type itemType.     ""the type of the tensors""

Instance variables:
- itemType: the ORTValueType of what a sequence holds
"
Class {
	#name : 'ORTSequenceType',
	#superclass : 'ORTValueType',
	#instVars : [
		'itemType'
	],
	#category : 'ONNXRuntime-Types',
	#package : 'ONNXRuntime',
	#tag : 'Types'
}

{ #category : 'instance creation' }
ORTSequenceType class >> of: aValueType [

	^ self new
		  itemType: aValueType;
		  yourself
]

{ #category : 'checking' }
ORTSequenceType >> check: anORTValue [
	"The library does not look at the shape of each tensor. I do, when the model declares one: the number of dimensions, and each dimension that is fixed."

	super check: anORTValue.
	itemType shape ifNil: [ ^ self ].
	anORTValue itemShapes withIndexDo: [ :shape :index |
		ORTError atItem: index during: [ itemType checkType: (ORTTensorType code: itemType code shape: shape) ] ]
]

{ #category : 'checking' }
ORTSequenceType >> checkType: aValueType [

	(aValueType isSequence and: [ aValueType itemType description = itemType description ]) ifFalse: [
		self refuse: aValueType description ]
]

{ #category : 'accessing' }
ORTSequenceType >> description [

	^ 'seq({1})' format: { itemType description }
]

{ #category : 'testing' }
ORTSequenceType >> isSequence [

	^ true
]

{ #category : 'testing' }
ORTSequenceType >> isSupported [
	"The library makes no sequence of sequences. The values of the maps of a sequence are float numbers."

	itemType isSupported ifFalse: [ ^ false ].
	^ itemType isTensor or: [ itemType isMap and: [ itemType itemType type = #float ] ]
]

{ #category : 'accessing' }
ORTSequenceType >> itemType [
	"The type of the values that a sequence holds."

	^ itemType
]

{ #category : 'initialization' }
ORTSequenceType >> itemType: aValueType [

	itemType := aValueType
]

{ #category : 'converting' }
ORTSequenceType >> readFrom: anAddress of: aRuntime [

	^ (1 to: (aRuntime countItemsOf: anAddress))
		  collect: [ :index |
				  ORTError
					  atItem: index
					  during: [ aRuntime useItemAt: index - 1 of: anAddress during: [ :item | itemType readFrom: item of: aRuntime ] ] ]
		  as: Array
]

{ #category : 'converting' }
ORTSequenceType >> valueFrom: anObject in: aRuntime [
	"Each element of the array becomes a value of its own: two tensors of the same shape are not one larger tensor."

	| items |
	(ORTTensor isNested: anObject) ifFalse: [
			ORTInvalidValueError signal: ('It must be an array with the values of {1}, not {2}.' format: {
						 self description.
						 (anObject printStringLimitedTo: 100) }) ].
	anObject ifEmpty: [ ORTEmptySequenceError signalFor: self ].
	items := OrderedCollection new: anObject size.
	^ [
		  anObject withIndexDo: [ :each :index | ORTError atItem: index during: [ items add: (itemType valueFrom: each in: aRuntime) ] ].
		  ORTSequence withAll: items in: aRuntime ] ensure: [ items do: [ :each | each close ] ]
]

{ #category : 'converting' }
ORTSequenceType >> valueOnAddress: anAddress of: aRuntime [

	self checkSupported.
	^ ORTSequence new
		  address: anAddress of: aRuntime type: self;
		  yourself
]
