"
I call the functions of a table of function pointers, by their names. ONNX Runtime has two: the struct OrtApiBase, which its only exported symbol answers, and the struct OrtApi, which holds everything else.

A function that answers a status signals an ORTStatusError when the status is an error, and the status is released.

Example:

	ORTRuntime current table call: 'GetBuildInfoString' with: #(  ) ""the address of a C string""

Instance variables:
- address: where the table is in memory
- entries: a dictionary of ORTApiEntry by name
- functions: the functions already called, by name
"
Class {
	#name : 'ORTFunctionTable',
	#superclass : 'Object',
	#instVars : [
		'address',
		'entries',
		'functions'
	],
	#category : 'ONNXRuntime-Native',
	#package : 'ONNXRuntime',
	#tag : 'Native'
}

{ #category : 'instance creation' }
ORTFunctionTable class >> on: anExternalAddress entries: aDictionary [

	^ self new
		  address: anExternalAddress entries: aDictionary;
		  yourself
]

{ #category : 'accessing' }
ORTFunctionTable >> address [

	^ address
]

{ #category : 'initialization' }
ORTFunctionTable >> address: anExternalAddress entries: aDictionary [

	address := anExternalAddress.
	entries := aDictionary.
	functions := Dictionary new
]

{ #category : 'accessing' }
ORTFunctionTable >> addressOf: aName [
	"The address of a function, read at its position in the table."

	^ address pointerAt: (self entryNamed: aName) position * ExternalAddress wordSize + 1
]

{ #category : 'calling' }
ORTFunctionTable >> call: aName with: arguments [
	"Call a function and answer what it returns: a number, an address or nil. A status is checked and never answered."

	| entry result |
	entry := self entryNamed: aName.
	result := TFSameThreadRunner uniqueInstance
		          invokeFunction: (functions at: aName ifAbsentPut: [ self functionFor: entry ])
		          withArguments: (entry marshall: arguments).
	entry returnsStatus ifFalse: [ ^ result ].
	result isNull ifFalse: [ self signalStatus: result from: aName ].
	^ nil
]

{ #category : 'accessing' }
ORTFunctionTable >> entries [

	^ entries
]

{ #category : 'accessing' }
ORTFunctionTable >> entryNamed: aName [

	^ entries at: aName ifAbsent: [ ORTError signal: 'The C API has no function named ' , aName ]
]

{ #category : 'private' }
ORTFunctionTable >> functionFor: anEntry [

	^ TFExternalFunction fromAddress: (self addressOf: anEntry name) definition: anEntry definition
]

{ #category : 'private' }
ORTFunctionTable >> messageOf: aStatus [
	"The message may hold a name of the model that is not in UTF-8. It must not hide the error: each of its bytes becomes a character then."

	| bytes |
	bytes := (self call: 'GetErrorMessage' with: { aStatus }) bytesFromCString.
	^ [ ORTInvalidStringError decode: bytes ]
		  on: ORTInvalidStringError
		  do: [ :error | bytes asString ]
]

{ #category : 'private' }
ORTFunctionTable >> signalStatus: aStatus from: aName [
	"The message is in the memory of the status: it is copied before the release."

	| error |
	error := [
	         ORTStatusError new
		         function: aName
		         code: (self call: 'GetErrorCode' with: { aStatus })
		         message: (self messageOf: aStatus) ] ensure: [ self call: 'ReleaseStatus' with: { aStatus } ].
	error signal
]
