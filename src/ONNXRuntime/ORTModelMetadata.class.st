"
I am what the author of a model wrote about it. A text that the model does not have is an empty string.

Example:

	metadata := session metadata.
	metadata producer.    ""'skl2onnx'""
	metadata version.     ""1""
	metadata custom at: 'author' ifAbsent: [ 'unknown' ]

Instance variables:
- producer: the tool that wrote the model
- graphName, graphDescription: the name and the description of its graph
- domain: a name space for the model
- description: a description of the model
- version: an integer
- custom: a dictionary of strings, for everything else
"
Class {
	#name : 'ORTModelMetadata',
	#superclass : 'Object',
	#instVars : [
		'producer',
		'graphName',
		'domain',
		'description',
		'graphDescription',
		'version',
		'custom'
	],
	#category : 'ONNXRuntime-Sessions',
	#package : 'ONNXRuntime',
	#tag : 'Sessions'
}

{ #category : 'instance creation' }
ORTModelMetadata class >> at: anAddress of: aRuntime [

	^ self new
		  readFrom: anAddress of: aRuntime;
		  yourself
]

{ #category : 'accessing' }
ORTModelMetadata >> custom [

	^ custom
]

{ #category : 'private' }
ORTModelMetadata >> customFrom: anAddress of: aRuntime [

	^ (self customKeysFrom: anAddress of: aRuntime)
		  collect: [ :key |
				  key -> (aRuntime stringFrom: [ :out |
						   aRuntime call: 'ModelMetadataLookupCustomMetadataMap' with: {
								   anAddress.
								   aRuntime allocator.
								   (aRuntime cStringFrom: key).
								   out } ]) ]
		  as: Dictionary
]

{ #category : 'private' }
ORTModelMetadata >> customKeysFrom: anAddress of: aRuntime [
	"The C API allocates the array and each of its strings."

	| keys count |
	count := ByteArray new: 8.
	keys := aRuntime addressFrom: [ :out |
			        aRuntime call: 'ModelMetadataGetCustomMetadataMapKeys' with: {
					        anAddress.
					        aRuntime allocator.
					        out.
					        count } ].
	keys isNull ifTrue: [ ^ #(  ) ].
	^ [
		  (1 to: (count int64AtOffset: 0))
			  collect: [ :index |
			  aRuntime stringFrom: [ :out | out pointerAt: 1 put: (keys pointerAt: index - 1 * ExternalAddress wordSize + 1) ] ]
			  as: Array ] ensure: [
			  aRuntime call: 'AllocatorFree' with: {
					  aRuntime allocator.
					  keys } ]
]

{ #category : 'accessing' }
ORTModelMetadata >> description [

	^ description
]

{ #category : 'accessing' }
ORTModelMetadata >> domain [

	^ domain
]

{ #category : 'accessing' }
ORTModelMetadata >> graphDescription [

	^ graphDescription
]

{ #category : 'accessing' }
ORTModelMetadata >> graphName [

	^ graphName
]

{ #category : 'accessing' }
ORTModelMetadata >> producer [

	^ producer
]

{ #category : 'initialization' }
ORTModelMetadata >> readFrom: anAddress of: aRuntime [

	producer := self string: 'ModelMetadataGetProducerName' from: anAddress of: aRuntime.
	graphName := self string: 'ModelMetadataGetGraphName' from: anAddress of: aRuntime.
	domain := self string: 'ModelMetadataGetDomain' from: anAddress of: aRuntime.
	description := self string: 'ModelMetadataGetDescription' from: anAddress of: aRuntime.
	graphDescription := self string: 'ModelMetadataGetGraphDescription' from: anAddress of: aRuntime.
	version := self versionFrom: anAddress of: aRuntime.
	custom := self customFrom: anAddress of: aRuntime
]

{ #category : 'private' }
ORTModelMetadata >> string: aFunction from: anAddress of: aRuntime [

	^ aRuntime stringFrom: [ :out |
			  aRuntime call: aFunction with: {
					  anAddress.
					  aRuntime allocator.
					  out } ]
]

{ #category : 'accessing' }
ORTModelMetadata >> version [

	^ version
]

{ #category : 'private' }
ORTModelMetadata >> versionFrom: anAddress of: aRuntime [

	| out |
	out := ByteArray new: 8.
	aRuntime call: 'ModelMetadataGetVersion' with: {
			anAddress.
			out }.
	^ out int64AtOffset: 0
]
