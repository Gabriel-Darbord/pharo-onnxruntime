"
I am a function table that counts the calls of each function, to check that what was made is released.

Example:

	(ORTCountingTable during: [ (ORTTensor from: 1 type: #float) close ]) occurrencesOf: 'ReleaseValue'. ""1""

Instance variables:
- calls: a bag of names of functions
"
Class {
	#name : 'ORTCountingTable',
	#superclass : 'ORTFunctionTable',
	#instVars : [
		'calls'
	],
	#category : 'ONNXRuntime-Tests-Support',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Support'
}

{ #category : 'counting' }
ORTCountingTable class >> during: aBlock [
	"A bag of the functions that the current runtime calls while the block is evaluated.
	Objects forgotten before are released first, so that they do not count."

	| runtime table counting |
	runtime := ORTRuntime current.
	3 timesRepeat: [
			Smalltalk garbageCollect.
			10 milliSeconds wait ].
	table := runtime table.
	counting := self on: table address entries: table entries.
	runtime table: counting.
	aBlock ensure: [ runtime table: table ].
	^ counting calls
]

{ #category : 'calling' }
ORTCountingTable >> call: aName with: arguments [

	calls add: aName.
	^ super call: aName with: arguments
]

{ #category : 'accessing' }
ORTCountingTable >> calls [

	^ calls
]

{ #category : 'initialization' }
ORTCountingTable >> initialize [

	super initialize.
	calls := Bag new
]
