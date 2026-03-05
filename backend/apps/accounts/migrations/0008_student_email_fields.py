from django.db import migrations, models


class Migration(migrations.Migration):

    dependencies = [
        ('accounts', '0007_subject_unique_subject_per_dept_sem_and_more'),
    ]

    operations = [
        migrations.AddField(
            model_name='removedstudentrecord',
            name='email',
            field=models.EmailField(blank=True, max_length=254),
        ),
        migrations.AddField(
            model_name='studentexamrecord',
            name='email',
            field=models.EmailField(blank=True, max_length=254),
        ),
    ]
