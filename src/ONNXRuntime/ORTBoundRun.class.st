"
I publish or invalidate the fixed buffers in the same step that decides a race between cancellation and completion. My frame owns the reservations. The runtime lock precedes the queue lock whenever I can end.

Example:

	run := binding evaluateAsync.
	run wait
"
Class {
	#name : 'ORTBoundRun',
	#superclass : 'ORTRun',
	#category : 'ONNXRuntime-Sessions',
	#package : 'ONNXRuntime',
	#tag : 'Sessions'
}

{ #category : 'cancelling' }
ORTBoundRun >> cancelBecause: reason [
	"Only a queued run can end here. Never wait for a running call."

	state = #queued ifTrue: [ ^ queue runtime critical: [ super cancelBecause: reason ] ].
	^ super cancelBecause: reason
]

{ #category : 'private - ending' }
ORTBoundRun >> endAs: stateName with: result [
	"Only #abandon runs after restart. Nothing native survives then."

	(queue runtime isValid and: [ self isFinished not ]) ifTrue: [ frame finishWithSuccess: stateName = #completed ].
	super endAs: stateName with: result
]

{ #category : 'private - ending' }
ORTBoundRun >> finish [

	queue runtime critical: [ super finish ]
]
