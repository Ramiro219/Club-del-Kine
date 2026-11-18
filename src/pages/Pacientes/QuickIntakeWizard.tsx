import { CalendarPlus, CheckCircle2, ClipboardPlus, UserPlus } from 'lucide-react'
import { useState } from 'react'
import { PacienteForm } from './PacienteForm'
import { TratamientoForm } from '../Tratamientos/TratamientoForm'
import { TurnoForm } from '../Turnos/TurnoForm'
import { SesionForm } from '../Sesiones/SesionForm'

const steps=[{label:'Paciente',icon:UserPlus},{label:'Tratamiento',icon:ClipboardPlus},{label:'Turno',icon:CalendarPlus},{label:'Llegada',icon:CheckCircle2}]
const localDate=()=>{const now=new Date();return new Date(now.getTime()-now.getTimezoneOffset()*60000).toISOString().slice(0,10)}

export function QuickIntakeWizard({onFinish}:{onFinish:()=>void}){
  const[step,setStep]=useState(0),[patientId,setPatientId]=useState(''),[treatmentId,setTreatmentId]=useState(''),[turnId,setTurnId]=useState('')
  return <div className="quick-intake"><nav aria-label="Pasos del alta rápida">{steps.map(({label,icon:Icon},index)=><span key={label} className={index===step?'active':index<step?'done':''}><Icon size={16}/><b>{index+1}</b><small>{label}</small></span>)}</nav><div className="quick-intake-copy"><strong>{step===0?'Cargá los datos personales':step===1?'Iniciá el tratamiento':step===2?'Reservá el primer turno':'Registrá la llegada'}</strong><p>{step===0?'Al guardar, vas a continuar sin volver a buscar al paciente.':step===1?'La cobertura y el paciente ya quedan seleccionados.':step===2?'Elegí fecha, horario y box para este tratamiento.':'La sesión quedará vinculada al paciente, tratamiento y turno recién creados.'}</p>{step>0&&<button type="button" onClick={onFinish}>Finalizar por ahora</button>}</div>{step===0?<PacienteForm onCancel={onFinish} onSuccess={(id)=>{setPatientId(id);setStep(1)}}/>:step===1?<TratamientoForm pacienteId={patientId} onCancel={onFinish} onSuccess={(id)=>{setTreatmentId(id);setStep(2)}}/>:step===2?<TurnoForm initialDate={localDate()} initialPatientId={patientId} initialTreatmentId={treatmentId} onCancel={onFinish} onSuccess={(id)=>{setTurnId(id);setStep(3)}}/>:<SesionForm pacienteId={patientId} tratamientoId={treatmentId} turnoId={turnId} onCancel={onFinish} onSuccess={onFinish}/>}</div>
}
